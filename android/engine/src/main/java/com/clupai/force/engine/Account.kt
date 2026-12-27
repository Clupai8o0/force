package com.clupai.force.engine

import com.clupai.force.engine.core.Model
import com.clupai.force.engine.core.Server
import java.util.concurrent.Executor

/**
 * The sign-in on this phone (D49). Only `models` and what it returns are used off the main thread.
 * `changed` hears true when a sign-in or a sign-out landed, and false when only `ending` or `failed` did.
 */
class Account(
    private val server: Server,
    private val keys: Keys,
    private val work: Executor,
    private val main: Executor,
    private val changed: (Boolean) -> Unit,
) {
    val signedIn: Boolean get() = keys.has(NAME)
    var ending = false
        private set
    var failed = false
        private set

    // Kept with the address it is for: a build with another address must not send it there.
    private fun token(): String? = synchronized(keys) {
        val saved = keys.read(NAME) ?: return null
        val start = server.address + " "
        if (saved.startsWith(start)) {
            return saved.removePrefix(start)
        }
        keys.remove(NAME)
        return null
    }

    private fun save(token: String): Boolean = keys.save(NAME, "${server.address} $token")

    fun door() = Door(server, save = { token ->
        save(token).also { saved ->
            if (saved) {
                main.execute {
                    failed = false
                    changed(true)
                }
            }
        }
    }, work, main)

    /** The server's models, for as long as this sign-in is the one here and no key has been saved since. */
    fun models(): List<Model> {
        val token = token() ?: return emptyList()
        return server.models(token) { !keys.own && token() == token }
    }

    fun end(deleting: Boolean) {
        if (ending) {
            return
        }
        // The sign-in the person is looking at. A newer one can land before this is sent, and it is left alone.
        val token = token()
        ending = true
        failed = false
        changed(false)
        work.execute {
            val gone = token != null && if (deleting) server.forget(token) else server.leave(token)
            val newer = synchronized(keys) {
                val saved = token()
                if (gone && saved == token) {
                    keys.remove(NAME)
                }
                gone && saved != null && saved != token
            }
            main.execute {
                ending = false
                failed = !newer && (!gone || signedIn)
                changed(!newer && !failed)
            }
        }
    }

    /** Settings was left, and what went wrong there goes with it. */
    fun left() {
        failed = false
    }

    private companion object {
        const val NAME = "server"
    }
}
