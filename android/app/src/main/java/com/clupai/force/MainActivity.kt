package com.clupai.force

import android.Manifest
import android.accessibilityservice.AccessibilityServiceInfo
import android.annotation.SuppressLint
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.View
import android.view.accessibility.AccessibilityManager
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher

class MainActivity : Activity() {
    private enum class Screen { LIST, EDIT, SETTINGS, EXPLAIN }

    private val app get() = application as ForceApp
    private var screen = Screen.LIST
    private var view: View? = null
    private var back: Any? = null

    /** Once a minute while the app is open, so a new day shows itself. */
    private val clock = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            (view as? ListScreen)?.refresh()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.setDecorFitsSystemWindows(false)
        val saved = savedInstanceState?.getString("screen")
        go(if (saved != null) Screen.valueOf(saved) else home())
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString("screen", screen.name)
    }

    override fun onStart() {
        super.onStart()
        app.notices.match()
        registerReceiver(clock, IntentFilter(Intent.ACTION_TIME_TICK))
    }

    override fun onStop() {
        unregisterReceiver(clock)
        super.onStop()
    }

    override fun onResume() {
        super.onResume()
        // The permission may have changed.
        when (screen) {
            Screen.SETTINGS -> (view as? SettingsScreen)?.refresh()
            Screen.EXPLAIN -> if (isAllowed()) go(home())
            Screen.LIST, Screen.EDIT -> Unit
        }
    }

    /** The takeover doesn't pause the app under it, so this is how the app learns that it has closed. */
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            (view as? ListScreen)?.refresh()
        }
    }

    /** With no habits yet, the edit box is the first screen. */
    private fun home() = if (app.store?.text?.isEmpty() == true) Screen.EDIT else Screen.LIST

    private fun go(next: Screen) {
        screen = next
        val view = when (next) {
            Screen.LIST -> ListScreen(this, app, edit = { go(Screen.EDIT) }, settings = { go(Screen.SETTINGS) })
            Screen.EDIT -> EditScreen(this, app, ::edited)
            Screen.SETTINGS -> SettingsScreen(this, app, ::isAllowed, { go(Screen.EXPLAIN) }, { go(home()) })
            Screen.EXPLAIN -> ExplainScreen(this, ::openPermission) { go(home()) }
        }
        this.view = view
        setContentView(view)
        catchBack(next != home())
    }

    private fun edited(saved: Boolean) {
        if (saved) {
            askToNotify()
        }
        // The first list is the moment to ask, because without it Force can only wait to be opened.
        go(if (saved && home() == Screen.LIST && !isAllowed()) Screen.EXPLAIN else home())
        app.changed()
    }

    private fun isAllowed(): Boolean =
        getSystemService(AccessibilityManager::class.java)
            .getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
            .any { it.resolveInfo.serviceInfo.packageName == packageName }

    /** Android stops showing this by itself after two refusals. */
    private fun askToNotify() {
        val settings = app.store?.settings ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && home() == Screen.LIST &&
            (settings.remind || settings.pin)) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 0)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        app.notices.match()
    }

    private fun openPermission() {
        go(Screen.SETTINGS)
        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
    }

    /** Back goes home first, then out. Only caught when there is somewhere to go back to. */
    private fun catchBack(on: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return
        }
        val old = back as? OnBackInvokedCallback
        if (on && old == null) {
            val callback = OnBackInvokedCallback { go(home()) }
            onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, callback)
            back = callback
        } else if (!on && old != null) {
            onBackInvokedDispatcher.unregisterOnBackInvokedCallback(old)
            back = null
        }
    }

    @Deprecated("Android 12 and older only. `catchBack` covers the rest.")
    @SuppressLint("GestureBackNavigation")
    override fun onBackPressed() {
        if (screen == home()) {
            @Suppress("DEPRECATION")
            super.onBackPressed()
        } else {
            go(home())
        }
    }
}
