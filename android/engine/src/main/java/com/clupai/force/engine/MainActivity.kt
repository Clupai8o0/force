package com.clupai.force.engine

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.text.InputType
import android.util.TypedValue
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import com.clupai.force.Ash
import com.clupai.force.BODY
import com.clupai.force.Page
import com.clupai.force.TITLE
import com.clupai.force.dp
import com.clupai.force.label
import com.clupai.force.round

class MainActivity : Activity() {
    private enum class Screen { TODAY, REVIEW_7, REVIEW_28, SETTINGS, SIGN_IN, SENT }

    private val app get() = application as EngineApp
    private var screen = Screen.TODAY
    private var sentFrom = Screen.TODAY
    private var back: Any? = null
    private val today by lazy {
        TodayScreen(
            this, app,
            review = {
                // Only this tap opens a review. Showing its screen again asks nobody.
                app.desk.open(it)
                go(if (it == 7) Screen.REVIEW_7 else Screen.REVIEW_28)
            },
            sent = { go(Screen.SENT) },
            settings = { go(Screen.SETTINGS) },
        )
    }
    private val week by lazy { ReviewScreen(this, app, 7) }
    private val month by lazy { ReviewScreen(this, app, 28) }
    private val settings by lazy { SettingsScreen(this, app, sent = { go(Screen.SENT) }, signIn = { go(Screen.SIGN_IN) }) }
    private var signIn: SignInScreen? = null
    private val sent by lazy { SentScreen(this, app.desk) }
    private lateinit var page: EnginePage
    private val changed: () -> Unit = { settle() }

    // It can land once its screen is left. Today would stand at `Asking…` then, with nobody asked.
    private val account: () -> Unit = {
        if (screen == Screen.TODAY) {
            app.desk.front()
        }
    }

    private val Screen.span
        get() = when (this) {
            Screen.REVIEW_7 -> 7
            Screen.REVIEW_28 -> 28
            else -> null
        }

    // A review's screen is there only while it has a review to show. Today says why there is none.
    private fun reviewGone() = screen.span?.let { app.desk.review(it) == null } ?: false

    private fun settle() {
        if (reviewGone()) {
            go(Screen.TODAY)
        } else {
            page.refresh()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.setDecorFitsSystemWindows(false)
        screen = savedInstanceState?.getString("screen")?.let { Screen.valueOf(it) } ?: Screen.TODAY
        sentFrom = savedInstanceState?.getString("sentFrom")?.let { Screen.valueOf(it) } ?: Screen.TODAY
        if (screen == Screen.SIGN_IN) {
            screen = Screen.SETTINGS
        }
        // The phone closed the app with a review open. Nobody tapped it this time, so nobody is asked.
        if (reviewGone()) {
            screen = Screen.TODAY
        }
        show()
    }

    // Android's own question, so that `Asking…` can show (D46). Its answer changes nothing here. `asking` is
    // only that the question is on screen now, so a second is not put over it. It is no note of having asked.
    private var asking = false

    private fun askToNotify() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU || asking) {
            return
        }
        val name = Manifest.permission.POST_NOTIFICATIONS
        val allowed = checkSelfPermission(name) == PackageManager.PERMISSION_GRANTED
        if (asksToNotify(Build.VERSION.SDK_INT, allowed, shouldShowRequestPermissionRationale(name))) {
            asking = true
            requestPermissions(arrayOf(name), 1)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        asking = false
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString("screen", if (screen == Screen.SIGN_IN) Screen.SETTINGS.name else screen.name)
        outState.putString("sentFrom", sentFrom.name)
    }

    override fun onStart() {
        super.onStart()
        app.desk.onChange = changed
        app.onAccount = account
        app.came()
        (page as? SettingsScreen)?.opened()
        settle()
        // Each opening, not each new screen: one sent to the back unanswered is asked again when it returns.
        askToNotify()
    }

    override fun onResume() {
        super.onResume()
        app.desk.front()
    }

    override fun onStop() {
        // A new screen that took this one's place listens for itself, and the app has not left. Leave both alone.
        val showing = app.desk.onChange === changed
        if (showing) {
            app.desk.onChange = {}
            app.onAccount = {}
        }
        if (showing) {
            (page as? SettingsScreen)?.left()
        } else {
            (page as? SettingsScreen)?.saveNames()
        }
        if (showing && !isChangingConfigurations) {
            app.left()
        }
        super.onStop()
    }

    private fun go(next: Screen) {
        if (screen == Screen.SETTINGS) {
            settings.left()
        }
        if (screen == Screen.SIGN_IN) {
            signIn?.left()
            signIn = null
        }
        if (next == Screen.SENT) {
            sentFrom = screen
        }
        window.insetsController?.hide(WindowInsets.Type.ime())
        screen = next
        show()
        if (next == Screen.TODAY) {
            app.desk.front()
        }
    }

    private fun show() {
        page = when (screen) {
            Screen.TODAY -> today
            Screen.REVIEW_7 -> week
            Screen.REVIEW_28 -> month
            Screen.SETTINGS -> settings
            Screen.SIGN_IN -> signIn ?: SignInScreen(this, requireNotNull(app.account).door()) { go(Screen.SETTINGS) }.also { signIn = it }
            Screen.SENT -> sent
        }
        setContentView(page)
        catchBack(screen != Screen.TODAY)
        (page as? SettingsScreen)?.opened()
        page.refresh()
    }

    private fun stepBack() {
        go(when (screen) {
            Screen.SENT -> sentFrom
            Screen.SIGN_IN -> Screen.SETTINGS
            else -> Screen.TODAY
        })
    }

    override fun onDestroy() {
        signIn?.left()
        signIn = null
        super.onDestroy()
    }

    private fun catchBack(on: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return
        }
        val old = back as? OnBackInvokedCallback
        if (on && old == null) {
            val callback = OnBackInvokedCallback { stepBack() }
            onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, callback)
            back = callback
        } else if (!on && old != null) {
            onBackInvokedDispatcher.unregisterOnBackInvokedCallback(old)
            back = null
        }
    }

    @Deprecated("Only Android 12 still uses this. Later versions use catchBack.")
    @SuppressLint("GestureBackNavigation")
    override fun onBackPressed() {
        if (screen == Screen.TODAY) {
            @Suppress("DEPRECATION")
            super.onBackPressed()
        } else {
            stepBack()
        }
    }
}

/** One scrolling column. Swapping pages and refreshing their contents are separate operations. */
internal abstract class EnginePage(context: Context) : Page(context) {
    private val rows = LinearLayout(context).apply { orientation = VERTICAL }

    init {
        add(ScrollView(context).apply { addView(rows, MATCH_PARENT, WRAP_CONTENT) }, weight = 1f)
    }

    protected fun put(view: View, top: Int = 0) {
        rows.addView(view, LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(top) })
    }

    protected fun title(words: Int, top: Int = 0) {
        put(context.label(context.getText(words), TITLE, bold = true).apply { isAccessibilityHeading = true }, top)
    }

    protected fun box(flags: Int) = EditText(context).apply {
        inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS or flags
        isSaveEnabled = false
        importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
        imeOptions = imeOptions or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
        background = context.round(Ash.BG2)
        minHeight = dp(48)
        setPadding(dp(16), dp(12), dp(16), dp(12))
        setTextSize(TypedValue.COMPLEX_UNIT_SP, BODY)
        setTextColor(Ash.INK)
        setHintTextColor(Ash.INK3)
    }

    abstract fun refresh()
}
