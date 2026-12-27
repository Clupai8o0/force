package com.clupai.force.engine

import com.clupai.force.engine.core.Model
import com.clupai.force.engine.core.Server
import com.clupai.force.engine.core.ServerException
import java.net.URLEncoder
import java.util.concurrent.Executor

/**
 * The sign-in on this phone (D49). `work` does one thing at a time: a sign-in and the end of one never overlap.
 * `changed` hears true when a sign-in or a sign-out landed, and false for other changes on screen.
 */
class Account(
    private val server: Server,
    private val keys: Keys,
    private val work: Executor,
    private val main: Executor,
    private val changed: (Boolean) -> Unit,
) {
    // Kept under the address it is for: a build with another address neither sees it nor sends it.
    private val name = "server " + URLEncoder.encode(server.address, "UTF-8")

    // How many sign-ins have been saved, so the end of one knows a newer one when it meets it.
    @Volatile
    private var saves = 0

    /** The last of them the screens were told of: the sign-in a tap in Settings is about. */
    var shown = 0
        private set

    // The last of them whose old answers are gone. Until then an ask from before it could use it, and be paid for again.
    @Volatile
    private var ready = 0

    val signedIn: Boolean get() = keys.has(name)
    var ending = false
        private set

    /** Whether what is ending is the account, not only this phone's sign-in. */
    var deleting = false
        private set
    var failed = false
        private set

    var standing: Server.Paid? = null
        private set
    var paidFailed = false
        private set
    var onPaid: (Server.Paid?, Boolean) -> Unit = { _, _ -> }
    private var looking = false
    private var checking = false
    @Volatile
    private var checks = 0

    fun door() = Door(server, ::save, work, main)

    private fun save(token: String): Boolean {
        val old = keys.read(name)
        val saved = synchronized(keys) {
            if (!keys.save(name, token)) {
                return false
            }
            ++saves
        }
        main.execute {
            shown = saved
            failed = false
            standing = null
            paidFailed = false
            changed(true)
            ready = saved
            paid()
        }
        if (old != null && old != token) {
            work.execute { server.leave(old) }
        }
        return true
    }

    /** The server's models, for as long as no key and no sign-in has been saved or removed since. */
    fun models(): List<Model> = synchronized(keys) {
        if (saves != ready) {
            return emptyList()
        }
        val token = keys.read(name) ?: return emptyList()
        val at = keys.changes
        server.models(token) { keys.changes == at }
    }

    fun end(deleting: Boolean) {
        if (ending) {
            return
        }
        val at = shown
        ending = true
        this.deleting = deleting
        failed = false
        changed(false)
        work.execute {
            // A sign-in that landed since the tap is not the one the person was looking at. It is left alone.
            val newer = saves != at
            if (!newer) {
                val token = keys.read(name)
                if (token != null && if (deleting) server.forget(token) else server.leave(token)) {
                    keys.remove(name)
                }
            }
            main.execute {
                ending = false
                failed = !newer && signedIn
                if (!signedIn) {
                    checks++
                    standing = null
                    paidFailed = false
                    checking = false
                }
                changed(!newer && !failed)
            }
        }
    }

    fun opened() {
        if (looking) {
            return
        }
        looking = true
        if (!checking) {
            paid()
        }
    }

    fun paid() {
        if (!signedIn) {
            return
        }
        val request = ++checks
        val at = shown
        checking = true
        if (looking) {
            standing = null
            paidFailed = false
            changed(false)
        }
        work.execute {
            if (request != checks || at != saves) {
                return@execute
            }
            val token = keys.read(name)
            var out = false
            val answer = try {
                token?.let { server.paid(it) }
            } catch (error: Exception) {
                out = (error as? ServerException)?.status == 401
                null
            }
            main.execute show@ {
                if (request != checks || at != saves || !signedIn) {
                    return@show
                }
                checking = false
                if (!looking) {
                    return@show
                }
                standing = answer
                paidFailed = answer == null && !out
                onPaid(answer, out)
                changed(false)
            }
        }
    }

    /** Settings was left, and what went wrong there goes with it. */
    fun left() {
        failed = false
        looking = false
        checks++
        standing = null
        paidFailed = false
        checking = false
    }
}
