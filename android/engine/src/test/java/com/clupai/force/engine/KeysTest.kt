package com.clupai.force.engine

import android.security.keystore.KeyPermanentlyInvalidatedException
import java.io.File
import java.io.IOException
import java.security.UnrecoverableKeyException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import javax.crypto.AEADBadTagException
import kotlin.concurrent.thread
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import sun.misc.Unsafe

class KeysTest {
    @get:Rule
    val temp = TemporaryFolder()

    private val folder get() = File(temp.root, "keys")

    private fun invalidated(): KeyPermanentlyInvalidatedException {
        // The host's Android stub constructor throws. Keep the real type without running it.
        val field = Unsafe::class.java.getDeclaredField("theUnsafe").apply { isAccessible = true }
        val unsafe = field.get(null) as Unsafe
        return unsafe.allocateInstance(KeyPermanentlyInvalidatedException::class.java) as KeyPermanentlyInvalidatedException
    }

    private open class Reverse : Locker {
        override fun lock(plain: ByteArray): ByteArray? = plain.reversedArray()
        override fun open(locked: ByteArray): ByteArray? = locked.reversedArray()
        override fun renew() = Unit
    }

    // Locks nothing until it is made again.
    private class Stuck : Reverse() {
        var renewals = 0

        override fun lock(plain: ByteArray): ByteArray? = if (renewals == 0) null else super.lock(plain)

        override fun renew() {
            renewals++
        }
    }

    @Test
    fun aLockThatFailsIsMadeAgainWhenNoKeyWasLockedWithIt() {
        val fresh = Stuck()
        val keys = Keys(folder, fresh)
        assertTrue(keys.save("claude", "new"))
        assertEquals(1, fresh.renewals)
        assertEquals("new", keys.read("claude"))
    }

    @Test
    fun aLockThatFailsIsKeptWhileTheKeyBeingReplacedWasLockedWithIt() {
        assertTrue(Keys(folder, Reverse()).save("claude", "first"))
        // The fault may pass, and the new key may not save: the one in hand must still open.
        val stuck = Stuck()
        val keys = Keys(folder, stuck)
        assertFalse(keys.save("claude", "newer"))
        assertEquals(0, stuck.renewals)
        assertEquals("first", keys.read("claude"))
        // Once it is removed there is nothing to lose.
        keys.remove("claude")
        assertTrue(keys.save("claude", "newer"))
        assertEquals(1, stuck.renewals)
        assertEquals("newer", keys.read("claude"))
    }

    @Test
    fun aLockThatFailsIsKeptWhileAnotherKeyWasLockedWithIt() {
        assertTrue(Keys(folder, Reverse()).save("gpt", "first"))
        val stuck = Stuck()
        val keys = Keys(folder, stuck)
        assertFalse(keys.save("claude", "new"))
        assertEquals(0, stuck.renewals)
        assertEquals("first", keys.read("gpt"))
        assertFalse(keys.has("claude"))
        // A file left by a save that was cut short is not a key.
        keys.remove("gpt")
        File(folder, "gpt123.tmp").writeText("half")
        assertTrue(keys.save("claude", "new"))
        assertEquals(1, stuck.renewals)
    }

    @Test
    fun aLockThatFailsIsKeptWhenSavedKeysCannotBeLookedFor() {
        assertTrue(Keys(folder, Reverse()).save("gpt", "first"))
        // The folder is there, but the phone will not list it.
        val unlisted = object : File(folder.path) {
            override fun listFiles(): Array<File>? = null
        }
        val stuck = Stuck()
        assertFalse(Keys(unlisted, stuck).save("claude", "new"))
        assertEquals(0, stuck.renewals)
        assertEquals("first", Keys(folder, Reverse()).read("gpt"))
        // A folder that is not there holds no key, so the lock is made again.
        val missing = object : File(temp.root, "none") {
            override fun listFiles(): Array<File>? = null
        }
        val fresh = Stuck()
        assertTrue(Keys(missing, fresh).save("claude", "new"))
        assertEquals(1, fresh.renewals)
    }

    @Test
    fun savesOnlyLockedBytesAndReplacesOrRemovesOneKeyAtATime() {
        val keys = Keys(folder, Reverse())
        assertFalse(keys.has("claude"))
        assertNull(keys.read("claude"))
        assertFalse(keys.save("claude", " \r\n"))
        assertFalse(keys.has("claude"))
        assertTrue(keys.save("claude", "  first \r\n"))
        assertTrue(keys.has("claude"))
        assertEquals("tsrif", File(folder, "claude").readText())
        assertEquals("first", keys.read("claude"))
        assertTrue(keys.save("gpt", "another"))
        assertTrue(keys.save("claude", "second"))
        assertFalse(keys.save("claude", ""))
        assertEquals("second", keys.read("claude"))
        keys.remove("claude")
        assertFalse(keys.has("claude"))
        assertNull(keys.read("claude"))
        assertEquals("another", keys.read("gpt"))
    }

    @Test
    fun onlyAPermanentFailureRemovesTheFile() {
        val original = Keys(folder, Reverse())
        assertTrue(original.save("claude", "first"))
        val busy = Keys(folder, object : Reverse() {
            override fun open(locked: ByteArray): ByteArray? = throw IOException()
        })
        assertNull(busy.read("claude"))
        assertTrue(File(folder, "claude").isFile)
        assertEquals("first", original.read("claude"))
        val lost = Keys(folder, object : Reverse() {
            override fun open(locked: ByteArray): ByteArray? = null
        })
        assertTrue(lost.has("claude"))
        assertNull(lost.read("claude"))
        assertFalse(original.has("claude"))
    }

    @Test
    fun onlyBadTagsAndInvalidatedEntriesCanNeverOpen() {
        assertTrue(canNeverOpen(AEADBadTagException()))
        assertTrue(canNeverOpen(invalidated()))
        assertFalse(canNeverOpen(UnrecoverableKeyException()))
        assertFalse(canNeverOpen(IOException()))
    }

    @Test
    fun anInvalidatedLockRenewsOnceAndTriesAgain() {
        var tries = 0
        var renewals = 0
        val answer = lockWithRenewal(lock = {
            tries++
            if (tries == 1) {
                throw invalidated()
            }
            assertEquals(1, renewals)
            byteArrayOf(1, 2)
        }, renew = { renewals++ })
        assertArrayEquals(byteArrayOf(1, 2), answer)
        assertEquals(2, tries)
        assertEquals(1, renewals)
    }

    @Test
    fun aSecondInvalidationFailsWithoutAnotherRenewal() {
        var tries = 0
        var renewals = 0
        assertNull(lockWithRenewal(lock = {
            tries++
            throw invalidated()
        }, renew = { renewals++ }))
        assertEquals(2, tries)
        assertEquals(1, renewals)
    }

    @Test
    fun anyOtherLockFailureNeverRenews() {
        for (error in listOf(IOException(), UnrecoverableKeyException(), AEADBadTagException())) {
            var tries = 0
            var renewals = 0
            assertNull(lockWithRenewal(lock = {
                tries++
                throw error
            }, renew = { renewals++ }))
            assertEquals(1, tries)
            assertEquals(0, renewals)
        }
    }

    @Test
    fun aFailedRenewalDoesNotTryLockingAgain() {
        var tries = 0
        var renewals = 0
        assertNull(lockWithRenewal(lock = {
            tries++
            throw invalidated()
        }, renew = {
            renewals++
            throw IOException()
        }))
        assertEquals(1, tries)
        assertEquals(1, renewals)
    }

    @Test(timeout = 10000)
    fun aFailedReadNeverRemovesAKeySavedInTheMeantime() {
        val opening = CountDownLatch(1)
        val finishRead = CountDownLatch(1)
        val saving = CountDownLatch(1)
        val keys = Keys(folder, object : Reverse() {
            var failed = false

            override fun open(locked: ByteArray): ByteArray? {
                if (!failed) {
                    failed = true
                    opening.countDown()
                    check(finishRead.await(5, TimeUnit.SECONDS))
                    return null
                }
                return super.open(locked)
            }
        })
        assertTrue(keys.save("claude", "first"))
        var read: String? = "not read"
        var didSave = false
        val reader = thread { read = keys.read("claude") }
        var writer: Thread? = null
        try {
            assertTrue(opening.await(3, TimeUnit.SECONDS))
            val savingThread = thread {
                saving.countDown()
                didSave = keys.save("claude", "newer")
            }
            writer = savingThread
            assertTrue(saving.await(3, TimeUnit.SECONDS))
            // Saving must wait until the failed read has removed only its old bytes.
            val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(3)
            while (savingThread.state != Thread.State.BLOCKED && savingThread.isAlive && System.nanoTime() < deadline) {
                Thread.yield()
            }
            assertEquals(Thread.State.BLOCKED, savingThread.state)
        } finally {
            finishRead.countDown()
            reader.join(3000)
            writer?.join(3000)
        }
        assertFalse(reader.isAlive)
        assertFalse(writer?.isAlive ?: false)
        assertNull(read)
        assertTrue(didSave)
        assertEquals("newer", keys.read("claude"))
    }

    @Test
    fun failedLockLeavesTheOldKeyAlone() {
        val original = Keys(folder, Reverse())
        assertTrue(original.save("gpt", "first"))
        val failed = Keys(folder, object : Reverse() {
            override fun lock(plain: ByteArray): ByteArray? = null
        })
        assertFalse(failed.save("claude", "new"))
        assertFalse(failed.save("gpt", "new"))
        assertEquals("first", original.read("gpt"))
        assertEquals(listOf("gpt"), folder.list()?.toList())
    }

    @Test
    fun failedMoveLeavesNoTemporaryFile() {
        val keys = Keys(folder, Reverse())
        val target = File(folder, "gpt")
        assertTrue(target.mkdirs())
        assertFalse(keys.save("gpt", "new"))
        assertTrue(target.isDirectory)
        assertEquals(listOf("gpt"), folder.list()?.toList())
    }
}
