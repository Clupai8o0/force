package com.clupai.force

import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Insets
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.widget.LinearLayout
import android.widget.TextView

/** The Ash palette (D19). There is no accent here on purpose: the checklist never uses it. */
object Ash {
    const val BG = 0xFF101112.toInt()
    const val BG2 = 0xFF191B1D.toInt()
    const val INK = 0xFFEDEAE4.toInt()
    const val INK2 = 0xFFA8AEB3.toInt()
    const val INK3 = 0xFF7E858B.toInt()
}

const val HEADING = 32f
const val TITLE = 24f
const val BODY = 17f
const val SMALL = 15f

fun View.dp(value: Int): Int = context.dp(value)

fun Context.dp(value: Int): Int = (value * resources.displayMetrics.density + 0.5f).toInt()

fun Context.label(words: CharSequence, size: Float = BODY, color: Int = Ash.INK, bold: Boolean = false) =
    TextView(this).apply {
        text = words
        setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
        setTextColor(color)
        if (bold) {
            typeface = Typeface.create(Typeface.DEFAULT, 600, false)
        }
    }

/** A quiet text button, 48 high, that lights up while it is pressed. */
fun Context.quietButton(words: CharSequence, press: () -> Unit) = label(words, color = Ash.INK2).apply {
    gravity = Gravity.CENTER_VERTICAL
    minHeight = dp(48)
    minWidth = dp(48)
    setTextColor(ColorStateList(arrayOf(intArrayOf(android.R.attr.state_pressed), intArrayOf()), intArrayOf(Ash.INK, Ash.INK2)))
    setOnClickListener { press() }
    accessibilityDelegate = AsButton
}

/** The button that ends a screen: "Not now", "Save". */
fun Context.wideButton(words: CharSequence, filled: Boolean = false, press: () -> Unit) =
    label(words, color = if (filled) Ash.BG else Ash.INK, bold = true).apply {
        gravity = Gravity.CENTER
        minHeight = dp(52)
        background = pressable(round(if (filled) Ash.INK else Ash.BG2))
        setOnClickListener { press() }
        accessibilityDelegate = AsButton
    }

fun Context.round(color: Int) = GradientDrawable().apply {
    setColor(color)
    cornerRadius = dp(12).toFloat()
}

fun Context.pressable(content: GradientDrawable?) =
    RippleDrawable(ColorStateList.valueOf(0x33A8AEB3), content, content ?: round(Ash.INK))

private object AsButton : View.AccessibilityDelegate() {
    override fun onInitializeAccessibilityNodeInfo(host: View, info: android.view.accessibility.AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(host, info)
        info.className = "android.widget.Button"
    }
}

/** A full screen: one column, at most 560 wide, clear of the bars, the cutout and the keyboard. */
open class Page(context: Context) : LinearLayout(context) {
    private var edges = Insets.NONE

    init {
        orientation = VERTICAL
        setBackgroundColor(Ash.BG)
    }

    override fun onApplyWindowInsets(insets: WindowInsets): WindowInsets {
        edges = insets.getInsets(
            WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout() or WindowInsets.Type.ime(),
        )
        requestLayout()
        return WindowInsets.CONSUMED
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val room = MeasureSpec.getSize(widthMeasureSpec) - edges.left - edges.right
        val side = maxOf(dp(20), (room - dp(560)) / 2)
        setPadding(edges.left + side, edges.top + dp(20), edges.right + side, edges.bottom + dp(16))
        super.onMeasure(widthMeasureSpec, heightMeasureSpec)
    }

    protected fun add(view: View, top: Int = 0, weight: Float = 0f) {
        val height = if (weight > 0f) 0 else WRAP_CONTENT
        addView(view, LayoutParams(MATCH_PARENT, height, weight).apply { topMargin = dp(top) })
    }

    /** One line that says what went wrong. Takes no room until then. */
    protected fun messageLine() = context.label("").apply {
        visibility = View.GONE
        accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
    }

    protected fun TextView.say(words: Int?) {
        text = words?.let { context.getText(it) }
        visibility = if (words == null) View.GONE else View.VISIBLE
    }
}
