package com.clupai.force

import android.accessibilityservice.AccessibilityService
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.Configuration
import android.graphics.PixelFormat
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.view.ContextThemeWrapper
import android.view.WindowManager
import android.view.WindowManager.LayoutParams
import android.view.accessibility.AccessibilityEvent
import com.clupai.force.core.Takeover
import java.io.IOException
import java.time.Instant
import java.time.ZoneId

/**
 * Puts the list over whatever is on screen. Android starts this at boot and keeps it running, so there
 * is no notification, alarm or boot receiver. It reads nothing from the screen.
 */
class TakeoverService : AccessibilityService() {
    private val app get() = application as ForceApp
    private val handler = Handler(Looper.getMainLooper())
    private val lookAgain = Runnable { look() }
    private val finish = Runnable {
        if (cover != null && open() == 0) {
            close()
        }
    }
    private var cover: ListScreen? = null
    private var isRunning = false

    private val windows by lazy { getSystemService(WindowManager::class.java) }
    private val keyguard by lazy { getSystemService(KeyguardManager::class.java) }
    private val power by lazy { getSystemService(PowerManager::class.java) }
    private val audio by lazy { getSystemService(AudioManager::class.java) }
    private var calls: Any? = null

    private val events = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                Intent.ACTION_USER_PRESENT -> unlocked()
                Intent.ACTION_SCREEN_ON -> if (keyguard.isKeyguardLocked) look() else unlocked()
                else -> look()
            }
        }
    }

    override fun onServiceConnected() {
        if (isRunning) {
            return
        }
        isRunning = true
        registerReceiver(
            events,
            IntentFilter().apply {
                addAction(Intent.ACTION_USER_PRESENT)
                addAction(Intent.ACTION_SCREEN_ON)
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_TIME_CHANGED)
                addAction(Intent.ACTION_TIMEZONE_CHANGED)
                addAction(Intent.ACTION_DATE_CHANGED)
            },
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val listener = AudioManager.OnModeChangedListener { look() }
            audio.addOnModeChangedListener(mainExecutor, listener)
            calls = listener
        }
        app.onChange = ::look
        // Android may restart this at any time, so what counts is when the phone itself started.
        woke(app.now().epoch - SystemClock.elapsedRealtime() / 1000)
        look()
    }

    override fun onUnbind(intent: Intent?): Boolean {
        stop()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        stop()
        super.onDestroy()
    }

    private fun stop() {
        if (!isRunning) {
            return
        }
        isRunning = false
        app.onChange = {}
        unregisterReceiver(events)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (calls as? AudioManager.OnModeChangedListener)?.let { audio.removeOnModeChangedListener(it) }
            calls = null
        }
        handler.removeCallbacksAndMessages(null)
        hide()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) = Unit

    override fun onInterrupt() = Unit

    /** Text size, language or screen shape changed: draw it again. */
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (cover != null) {
            hide()
            look()
        }
    }

    private fun unlocked() {
        woke(app.now().epoch)
        look()
    }

    private fun woke(epoch: Long) {
        val store = app.store ?: return
        if (store.settings.every && (store.woke ?: 0) < epoch) {
            try {
                store.wake(epoch)
            } catch (_: IOException) {
                // Then this one unlock doesn't count. The other times still do.
            }
        }
    }

    /**
     * Puts the takeover up or takes it down to match the record. The only place that decides, from the
     * files and the clock alone (D8), so running it a hundred times is the same as running it once.
     */
    private fun look() {
        handler.removeCallbacks(lookAgain)
        val isOn = power.isInteractive
        val isFree = isOn && !keyguard.isKeyguardLocked && !isInCall()
        if (isFree && isDue()) {
            show()
        } else if (cover != null) {
            if (isFree && open() == 0) {
                // The last tick stays on screen for half a second.
                handler.removeCallbacks(finish)
                handler.postDelayed(finish, 500)
            } else {
                hide()
            }
        }
        val settings = app.store?.settings
        if (isOn && settings != null) {
            val minutes = Takeover.minutesToNext(settings, app.now().dayMinute).coerceAtMost(15)
            handler.postDelayed(lookAgain, minutes * 60_000L - System.currentTimeMillis() % 60_000)
        }
    }

    private fun isDue(): Boolean = try {
        app.store?.isDue(Instant.now(), ZoneId.systemDefault()) ?: false
    } catch (_: IOException) {
        false
    }

    private fun open(): Int = try {
        app.store?.items(app.now().day)?.count { !it.done } ?: 0
    } catch (_: IOException) {
        0
    }

    private fun isInCall(): Boolean = when (audio.mode) {
        AudioManager.MODE_RINGTONE, AudioManager.MODE_IN_CALL, AudioManager.MODE_IN_COMMUNICATION -> true
        else -> false
    }

    private fun show() {
        cover?.let {
            it.refresh()
            return
        }
        val view = ListScreen(ContextThemeWrapper(this, R.style.Theme_Force), app, notNow = ::close)
        val params = LayoutParams(
            LayoutParams.MATCH_PARENT,
            LayoutParams.MATCH_PARENT,
            LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            LayoutParams.FLAG_LAYOUT_IN_SCREEN or LayoutParams.FLAG_HARDWARE_ACCELERATED,
            PixelFormat.OPAQUE,
        )
        params.fitInsetsTypes = 0
        params.layoutInDisplayCutoutMode = LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
        params.title = getString(R.string.app_name)
        windows.addView(view, params)
        cover = view
    }

    private fun hide() {
        handler.removeCallbacks(finish)
        cover?.let { windows.removeViewImmediate(it) }
        cover = null
    }

    private fun close() {
        try {
            app.store?.close(app.now().epoch)
        } catch (_: IOException) {
            // It still closes, and comes back at the next look (D7).
        }
        hide()
    }
}
