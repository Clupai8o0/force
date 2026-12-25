package com.clupai.force

import android.Manifest
import android.accessibilityservice.AccessibilityService
import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import android.view.ContextThemeWrapper
import android.view.Gravity
import android.view.WindowInsets
import android.view.WindowManager
import android.view.WindowManager.LayoutParams
import android.view.accessibility.AccessibilityEvent
import com.clupai.force.core.Takeover
import java.io.IOException
import java.time.Instant
import java.time.ZoneId

/** Whether Android will tell Force that the phone is ringing, even on silent. */
fun Context.seesCalls(): Boolean =
    checkSelfPermission(Manifest.permission.READ_PHONE_STATE) == PackageManager.PERMISSION_GRANTED

/**
 * Puts the list over whatever is on screen. Android starts this at boot and keeps it running, so the
 * takeover needs no alarm or boot receiver of its own. It reads nothing from the screen.
 */
class TakeoverService : AccessibilityService() {
    private val app get() = application as ForceApp
    private val handler = Handler(Looper.getMainLooper())
    private val lookAgain = Runnable { look() }
    private val finish = Runnable {
        if (open() == 0) {
            hide()
        }
    }
    private var cover: ListScreen? = null
    private var isRunning = false

    private val windows by lazy { getSystemService(WindowManager::class.java) }
    private val keyguard by lazy { getSystemService(KeyguardManager::class.java) }
    private val power by lazy { getSystemService(PowerManager::class.java) }
    private val audio by lazy { getSystemService(AudioManager::class.java) }
    private val calls = AudioManager.OnModeChangedListener { look() }
    private val telephony by lazy { getSystemService(TelephonyManager::class.java) }
    private var callState: CallState? = null
    private var isOnPhone = false

    private val displays by lazy { getSystemService(DisplayManager::class.java) }

    /** Turned from one side to the other, the buttons change edge and nothing else says so. */
    private val turned = object : DisplayManager.DisplayListener {
        override fun onDisplayAdded(displayId: Int) = Unit

        override fun onDisplayRemoved(displayId: Int) = Unit

        override fun onDisplayChanged(displayId: Int) {
            val view = cover ?: return
            val params = view.layoutParams as LayoutParams
            if (fit(params)) {
                windows.updateViewLayout(view, params)
            }
        }
    }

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
        audio.addOnModeChangedListener(mainExecutor, calls)
        displays.registerDisplayListener(turned, handler)
        app.onChange = ::look
        // Android may restart this at any time, so what counts is when the phone itself started.
        val now = app.now().epoch
        woke(now - SystemClock.elapsedRealtime() / 1000, now)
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
        audio.removeOnModeChangedListener(calls)
        callState?.let { telephony.unregisterTelephonyCallback(it) }
        callState = null
        isOnPhone = false
        displays.unregisterDisplayListener(turned)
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
        val now = app.now().epoch
        woke(now, now)
        look()
        // Brings back a list notification that was swiped away.
        app.notices.match()
        // Android can say "unlocked" a moment before the lock screen has gone.
        handler.removeCallbacks(lookAgain)
        handler.postDelayed(lookAgain, 1000)
    }

    private fun woke(epoch: Long, now: Long) {
        val store = app.store ?: return
        if (store.settings.every) {
            try {
                store.wake(epoch, now)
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
        listenForCalls()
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

    /** Null when the list can't be read, which is not the same as nothing left. */
    private fun open(): Int? = try {
        app.store?.items(app.now().day)?.count { !it.done }
    } catch (_: IOException) {
        null
    }

    private fun isInCall(): Boolean = isOnPhone || when (audio.mode) {
        AudioManager.MODE_RINGTONE, AudioManager.MODE_CALL_SCREENING,
        AudioManager.MODE_IN_CALL, AudioManager.MODE_IN_COMMUNICATION -> true
        else -> false
    }

    /**
     * The audio mode stays put when the phone rings on silent. With the Phone permission Android says so
     * itself. Tried at every look, because the permission can arrive while this is already running.
     */
    private fun listenForCalls() {
        if (!isRunning || callState != null || !seesCalls()) {
            return
        }
        val listener = CallState { state ->
            val busy = state != TelephonyManager.CALL_STATE_IDLE
            if (isRunning && busy != isOnPhone) {
                isOnPhone = busy
                look()
            }
        }
        try {
            telephony.registerTelephonyCallback(mainExecutor, listener)
            callState = listener
        } catch (_: SecurityException) {
            // Taken back just now. The audio mode still counts.
        } catch (_: UnsupportedOperationException) {
            // No phone in this device.
        }
    }

    private fun show() {
        cover?.let {
            it.refresh()
            return
        }
        val view = ListScreen(ContextThemeWrapper(this, R.style.Theme_Force), app, notNow = ::close)
        val params = LayoutParams(
            LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            LayoutParams.FLAG_LAYOUT_IN_SCREEN or LayoutParams.FLAG_HARDWARE_ACCELERATED or
                LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.OPAQUE,
        )
        params.fitInsetsTypes = 0
        fit(params)
        params.layoutInDisplayCutoutMode = LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
        params.title = getString(R.string.app_name)
        windows.addView(view, params)
        cover = view
    }

    /**
     * All but the Back, Home and Recents buttons, on phones that have them. This window sits above them,
     * so Android would not keep it clear of them by itself. Taps there have to get past it too, which is
     * what FLAG_NOT_TOUCH_MODAL is for. Returns whether anything moved.
     */
    @SuppressLint("RtlHardcoded") // The buttons are at a real edge, whichever way the language reads.
    private fun fit(params: LayoutParams): Boolean {
        val screen = windows.currentWindowMetrics
        val buttons = screen.windowInsets.getInsets(WindowInsets.Type.tappableElement())
        val width = screen.bounds.width() - buttons.left - buttons.right
        val height = screen.bounds.height() - buttons.bottom
        if (params.x == buttons.left && params.width == width && params.height == height) {
            return false
        }
        params.gravity = Gravity.TOP or Gravity.LEFT
        params.x = buttons.left
        params.width = width
        params.height = height
        return true
    }

    private fun hide() {
        handler.removeCallbacks(finish)
        val view = cover ?: return
        cover = null
        // Ticking the last habit is a close too, even when a lock or a turn of the phone cuts it short.
        if (open() == 0) {
            writeClosed()
        }
        windows.removeViewImmediate(view)
    }

    /** "Not now" and Back. */
    private fun close() {
        writeClosed()
        hide()
    }

    private fun writeClosed() {
        try {
            app.store?.close(app.now().epoch)
        } catch (_: IOException) {
            // It still closes, and comes back at the next look (D7).
        }
    }
}

private class CallState(private val changed: (Int) -> Unit) :
    TelephonyCallback(), TelephonyCallback.CallStateListener {
    override fun onCallStateChanged(state: Int) = changed(state)
}
