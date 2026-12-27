package com.clupai.force.engine

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption.ATOMIC_MOVE
import java.nio.file.StandardCopyOption.REPLACE_EXISTING
import java.security.KeyStore
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal fun canNeverOpen(error: Exception): Boolean =
    error is AEADBadTagException || error is KeyPermanentlyInvalidatedException

// A key the phone has ended for good is made again at once: what it locked is already lost. Any other
// fault may pass, so it is left to `Keys`, which knows whether a saved key still needs this one.
internal fun lockWithRenewal(lock: () -> ByteArray?, renew: () -> Unit): ByteArray? {
    return try {
        lock()
    } catch (_: KeyPermanentlyInvalidatedException) {
        try {
            renew()
            lock()
        } catch (_: Exception) {
            null
        }
    } catch (_: Exception) {
        null
    }
}

interface Locker {
    fun lock(plain: ByteArray): ByteArray?

    /** Null means the bytes can never be opened. A temporary failure throws. */
    fun open(locked: ByteArray): ByteArray?

    /** Makes the lock again. Whatever the old one locked can never be opened after this. */
    fun renew()
}

class Keys(private val folder: File, private val locker: Locker) {
    /** How many times something was saved or removed. An ask can tell by it that its key may not be the one here now. */
    @get:Synchronized
    var changes = 0
        private set

    /** A key of the person's own is saved. */
    val own: Boolean get() = has("claude") || has("gpt")

    // If the phone cannot tell, treat it as saved.
    fun has(name: String): Boolean {
        return try {
            !Files.notExists(File(folder, name).toPath())
        } catch (_: Exception) {
            true
        }
    }

    // A failed read must never remove a newer key saved in the meantime.
    @Synchronized
    fun read(name: String): String? {
        val file = File(folder, name)
        return try {
            if (!file.isFile) {
                return null
            }
            val plain = locker.open(file.readBytes())
            if (plain == null) {
                remove(name)
                return null
            }
            plain.toString(Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    @Synchronized
    fun save(name: String, key: String): Boolean {
        val trimmed = key.trim()
        if (trimmed.isEmpty()) {
            return false
        }
        return try {
            val plain = trimmed.toByteArray(Charsets.UTF_8)
            val locked = locker.lock(plain) ?: relock(plain) ?: return false
            val directory = Files.createDirectories(folder.toPath())
            val temporary = Files.createTempFile(directory, name, ".tmp")
            try {
                Files.write(temporary, locked)
                Files.move(temporary, directory.resolve(name), ATOMIC_MOVE, REPLACE_EXISTING)
            } catch (_: Exception) {
                Files.deleteIfExists(temporary)
                return false
            }
            changes++
            true
        } catch (_: Exception) {
            false
        }
    }

    // A lock that fails may be broken for good, and then no key could ever be saved. With no key locked
    // by it there is nothing to lose, so it is made again. With one, the fault may pass, and a new lock
    // would shut that key out. That holds for the key being replaced too: the new one may not save.
    private fun relock(plain: ByteArray): ByteArray? {
        val saved = folder.listFiles()
        // A folder that cannot be listed may hold a key. Only a folder that is not there holds none.
        if (saved == null && !Files.notExists(folder.toPath())) {
            return null
        }
        if (saved.orEmpty().any { !it.name.endsWith(".tmp") }) {
            return null
        }
        locker.renew()
        return locker.lock(plain)
    }

    @Synchronized
    fun remove(name: String) {
        File(folder, name).delete()
        changes++
    }
}

class KeystoreLocker : Locker {
    @Synchronized
    private fun key(): SecretKey {
        val store = KeyStore.getInstance(STORE).apply { load(null) }
        val saved = store.getKey(ALIAS, null)
        if (saved != null) {
            return saved as SecretKey
        }
        val spec = KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setKeySize(256)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE).apply {
            init(spec)
        }.generateKey()
    }

    override fun lock(plain: ByteArray): ByteArray? {
        return lockWithRenewal(lock = {
            val cipher = Cipher.getInstance(CIPHER)
            cipher.init(Cipher.ENCRYPT_MODE, key())
            val iv = cipher.iv
            if (iv.size != IV_SIZE) {
                null
            } else {
                iv + cipher.doFinal(plain)
            }
        }, renew = ::renew)
    }

    @Synchronized
    override fun renew() {
        KeyStore.getInstance(STORE).apply { load(null) }.deleteEntry(ALIAS)
    }

    override fun open(locked: ByteArray): ByteArray? {
        if (locked.size <= IV_SIZE) {
            return null
        }
        return try {
            val cipher = Cipher.getInstance(CIPHER)
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, locked, 0, IV_SIZE))
            cipher.doFinal(locked, IV_SIZE, locked.size - IV_SIZE)
        } catch (error: Exception) {
            if (canNeverOpen(error)) {
                null
            } else {
                throw error
            }
        }
    }

    private companion object {
        const val STORE = "AndroidKeyStore"
        const val ALIAS = "force-engine"
        const val CIPHER = "AES/GCM/NoPadding"
        const val IV_SIZE = 12
    }
}
