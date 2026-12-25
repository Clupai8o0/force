package com.clupai.force

import android.app.Application
import com.clupai.force.core.Moment
import com.clupai.force.core.Store
import java.io.IOException
import java.time.Instant
import java.time.ZoneId

/** One store for the screens and the takeover. They run in one process, on the main thread. */
class ForceApp : Application() {
    private var opened: Store? = null

    val notices by lazy { Notices(this) }

    /** Set by the takeover while it is running, so a tick or a new setting makes it look again. */
    var onChange: () -> Unit = {}

    /** The list, a tick or a setting changed. */
    fun changed() {
        notices.match()
        onChange()
    }

    /** Null when the files are there but can't be read. Then nothing is written over them. */
    val store: Store?
        get() {
            if (opened == null) {
                opened = try {
                    Store(filesDir)
                } catch (_: IOException) {
                    null
                }
            }
            return opened
        }

    fun now(): Moment = Moment.at(Instant.now(), ZoneId.systemDefault(), store?.settings?.dayStart ?: 240)
}
