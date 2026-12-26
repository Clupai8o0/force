package com.clupai.force.engine

import android.annotation.SuppressLint
import android.app.ForegroundServiceStartNotAllowedException
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper

/**
 * Holds an ask that is under way once the app has left the front (D44). Android gives an app no time to
 * finish otherwise. It asks nobody: it keeps the app running until the answer lands, and is gone then.
 */
/**
 * Whether opening the app has Android ask to send notifications (D46). Android 12 starts with them on.
 * `refused` is Android's own memory of a No: nothing here is kept.
 */
internal fun asksToNotify(sdk: Int, allowed: Boolean, refused: Boolean) = sdk >= 33 && !allowed && !refused

class Hold : Service() {
    private val app get() = application as EngineApp

    // Android 14 and later end a short service after about three minutes. Android 12 and 13 have no such
    // limit, so there it keeps the same one itself.
    private val clock = Handler(Looper.getMainLooper())
    private val late = Runnable { end() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // The notice comes first, every time. Android ends an app whose service stops before it has shown one.
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(1, notice(), ServiceInfo.FOREGROUND_SERVICE_TYPE_SHORT_SERVICE)
            } else {
                startForeground(1, notice())
            }
        } catch (_: ForegroundServiceStartNotAllowedException) {
            // Android refused the hold; the ask goes on unheld as it did before D44.
            end()
            return START_NOT_STICKY
        }
        if (!app.holding) {
            // The answer landed, or the app came back, before this could start.
            end()
            return START_NOT_STICKY
        }
        app.hold = this
        if (Build.VERSION.SDK_INT < 34) {
            clock.removeCallbacks(late)
            clock.postDelayed(late, LIMIT)
        }
        return START_NOT_STICKY
    }

    // Only Android 14 and later call this override.
    @SuppressLint("NewApi")
    override fun onTimeout(startId: Int) {
        end()
    }

    /** Stops it. From here it is no longer the hold, so the app may start another at once. */
    fun end() {
        if (app.hold === this) {
            app.hold = null
        }
        stopSelf()
    }

    override fun onDestroy() {
        clock.removeCallbacks(late)
        if (app.hold === this) {
            app.hold = null
        }
        super.onDestroy()
    }

    private fun notice(): Notification {
        val channel = NotificationChannel("asking", getString(R.string.channel_asking), NotificationManager.IMPORTANCE_LOW)
        channel.setShowBadge(false)
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        return Notification.Builder(this, "asking")
            .setSmallIcon(R.drawable.ic_notice)
            .setContentTitle(getString(R.string.asking))
            .setContentIntent(open)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setOngoing(true)
            .setShowWhen(false)
            .build()
    }

    private companion object {
        const val LIMIT = 180_000L
    }
}
