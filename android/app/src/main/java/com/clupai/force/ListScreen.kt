package com.clupai.force

import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.os.Build
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.format.DateFormat
import android.text.style.ForegroundColorSpan
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.LinearLayout
import android.widget.ScrollView
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import com.clupai.force.core.Day
import com.clupai.force.core.Habit
import com.clupai.force.core.Item
import com.clupai.force.core.ListText
import java.io.IOException
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale

/**
 * Today's list. The app and the takeover are the same view: with [notNow] set it is the takeover,
 * which has one button and no way to wander off.
 */
class ListScreen(
    context: Context,
    private val app: ForceApp,
    private val notNow: (() -> Unit)? = null,
    private val edit: () -> Unit = {},
    private val settings: () -> Unit = {},
    private val isAllowed: () -> Boolean = { true },
    allow: () -> Unit = {},
) : Page(context) {
    private var today = ""
    private var day = ""
    private var kept = emptySet<String>()
    private var keptDay = ""
    private var showsWeek = false

    private val weekday = context.label("", HEADING, bold = true).apply { isAccessibilityHeading = true }
    private val date = context.label("", color = Ash.INK2)
    private val count = context.label("", color = Ash.INK2).apply { fontFeatureSettings = "tnum" }
    private val previous = context.quietButton(context.getText(R.string.prev_day_symbol)) { move(-1) }
    private val next = context.quietButton(context.getText(R.string.next_day_symbol)) { move(1) }
    private val rows = LinearLayout(context).apply { orientation = VERTICAL }
    private val message = messageLine()

    private val goal = context.label("").apply {
        visibility = GONE
        setLineSpacing(dp(3).toFloat(), 1f)
        setPadding(0, 0, 0, dp(20))
    }

    /** Names what was left open the last time it was on the list (D32). Takes no room until then. */
    private val left = context.label("", color = Ash.INK2).apply {
        visibility = GONE
        setLineSpacing(dp(3).toFloat(), 1f)
        setPadding(0, 0, 0, dp(12))
    }

    /** Says that the takeover can't come, and opens the way to fix it. Only the app has it. */
    private val blocked = if (notNow == null) blockedRow(allow) else null
    private val week = context.quietButton("") {
        showsWeek = !showsWeek
        show()
    }

    init {
        previous.contentDescription = context.getText(R.string.cd_previous_day)
        next.contentDescription = context.getText(R.string.cd_next_day)
        add(line(weekday, count))
        val dateLine = line(date)
        if (notNow == null) {
            for (arrow in listOf(previous, next)) {
                arrow.gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
                arrow.setTextSize(TypedValue.COMPLEX_UNIT_SP, TITLE)
                dateLine.addView(arrow)
            }
            // The arrows reach down into the space above the list, so they are easy to hit.
            dateLine.minimumHeight = dp(48)
        }
        add(dateLine)
        // The two lines scroll with the rows, so at a large text size they can't push the list off the screen.
        val column = LinearLayout(context).apply { orientation = VERTICAL }
        column.addView(goal, MATCH_PARENT, WRAP_CONTENT)
        column.addView(left, MATCH_PARENT, WRAP_CONTENT)
        blocked?.let { column.addView(it, MATCH_PARENT, WRAP_CONTENT) }
        column.addView(rows, MATCH_PARENT, WRAP_CONTENT)
        val list = ScrollView(context).apply { addView(column, MATCH_PARENT, WRAP_CONTENT) }
        add(list, top = if (notNow == null) 0 else 16, weight = 1f)
        add(message, top = 12)
        if (notNow != null) {
            add(context.wideButton(context.getText(R.string.action_not_now), press = notNow), top = 12)
        } else {
            val links = Flow(context, dp(24))
            links.addView(week)
            links.addView(context.quietButton(context.getText(R.string.action_edit_list), edit))
            links.addView(context.quietButton(context.getText(R.string.action_settings), settings))
            add(links, top = 8)
        }
        refresh()
    }

    /** One target for both parts, which wraps when they don't fit on one line. */
    private fun blockedRow(allow: () -> Unit) = context.quietButton("", allow).apply {
        text = SpannableStringBuilder(context.getText(R.string.blocked_words)).append(" ").append(
            context.getText(R.string.blocked_allow),
            ForegroundColorSpan(Ash.INK2),
            Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
        )
        setTextColor(Ash.INK)
        background = context.pressable(null)
    }

    /** Shown while Android has Accessibility off for Force and a takeover is switched on. */
    private fun showBlocked() {
        val row = blocked ?: return
        val on = app.store?.settings
        val wanted = on != null && (on.first || on.every || on.times.isNotEmpty())
        row.visibility = if (wanted && !isAllowed()) VISIBLE else GONE
    }

    /**
     * Only for today, and only from the ticks. If they can't be read the line stays as it was: no line would
     * say nothing was left open.
     */
    private fun showLeft() {
        val names = try {
            if (day == today) app.store?.leftOpen(today)?.map { it.name } else emptyList()
        } catch (_: IOException) {
            null
        } ?: return
        left.text = when (names.size) {
            0 -> ""
            1 -> context.getString(R.string.left_open_one, names[0])
            2 -> context.getString(R.string.left_open_two, names[0], names[1])
            3 -> context.getString(R.string.left_open_three, names[0], names[1], names[2])
            else -> context.getString(R.string.left_open_more, names[0], names[1], names.size - 2)
        }
        left.visibility = if (names.isEmpty()) GONE else VISIBLE
    }

    /** [first] takes the room and the rest sits at the right edge, all on one baseline. */
    private fun line(first: View, vararg rest: View) = LinearLayout(context).apply {
        addView(first, LayoutParams(0, WRAP_CONTENT, 1f))
        for (view in rest) {
            addView(view, LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply { marginStart = dp(12) })
        }
    }

    /**
     * Reads the clock and the list again, and draws only what is new. Someone looking at today moves on
     * with it; someone looking back stays put. With [cameUp] the list is on screen again after being away:
     * only then does the line about last time catch up with the ticks, so it never moves the rows under a
     * finger or while they are being read.
     */
    fun refresh(cameUp: Boolean = false) {
        // Before the early return: the permission can change while the list stays the same.
        showBlocked()
        goal.text = app.store?.goal
        goal.visibility = if (app.store?.goal == null) GONE else VISIBLE
        val current = app.now().day
        if (current == today && read() == habitRows().map { Item(it.habit, it.done) }) {
            if (cameUp) {
                showLeft()
            }
            return
        }
        if (day.isEmpty() || day == today) {
            day = current
        }
        if (current != today) {
            left.visibility = GONE
        }
        today = current
        show()
    }

    /**
     * Null when the files are there but can't be read. On an earlier day a row stays once shown, so a tick
     * taken off by mistake can be put back (D35). Only for the screen: nothing is saved, and it starts again
     * with every other day.
     */
    private fun read(): List<Item>? = try {
        if (keptDay != day) {
            keptDay = day
            kept = emptySet()
        }
        app.store?.items(day, today, kept)?.also { items -> kept = kept + items.map { it.habit.id } }
    } catch (_: IOException) {
        null
    }

    private fun habitRows() = (0 until rows.childCount).mapNotNull { rows.getChildAt(it) as? HabitRow }

    private fun move(days: Int) {
        day = Day.adding(days, day)
        show()
    }

    private fun show() {
        val store = app.store
        val shown = LocalDate.parse(day)
        val locale = Locale.getDefault()
        weekday.text = shown.dayOfWeek.getDisplayName(TextStyle.FULL_STANDALONE, locale)
        date.text = shown.format(DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, "dMMMM"), locale))
        val firstDay = store?.habits?.minOfOrNull { it.created } ?: today
        previous.visibility = if (day > firstDay) VISIBLE else GONE
        next.visibility = if (day < today) VISIBLE else GONE
        week.setText(if (showsWeek) R.string.action_show_times else R.string.action_last_7_days)

        rows.removeAllViews()
        message.say(null)
        val items = read()
        if (items == null) {
            message.say(R.string.error_read_list)
        } else if (items.isEmpty()) {
            rows.addView(context.label(context.getString(R.string.empty_day, weekday.text), color = Ash.INK2))
        } else {
            fill(items)
        }
        week.visibility = if (items.isNullOrEmpty()) GONE else VISIBLE
        showCount()
        if (items == null) {
            left.visibility = GONE
        } else {
            showLeft()
        }
    }

    private fun fill(items: List<Item>) {
        var timed = false
        for (item in items) {
            val row = HabitRow(context, item, if (showsWeek) marks(item.habit) else null)
            row.setOnClickListener { toggle(row) }
            val gap = timed && item.habit.minute == null
            timed = item.habit.minute != null
            rows.addView(row, LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = if (gap) dp(20) else 0 })
        }
    }

    private fun toggle(row: HabitRow) {
        val done = !row.done
        row.done = done
        row.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
        try {
            app.store?.tick(row.habit.id, day, done, app.now().epoch)
            message.say(null)
        } catch (_: IOException) {
            row.done = !done
            message.say(R.string.error_save_tick)
        }
        if (showsWeek) {
            row.week = marks(row.habit)
        }
        showCount()
        // The line about last time stays as it is, or it would change length and move the rows.
        app.changed()
    }

    private fun showCount() {
        val all = habitRows()
        count.visibility = if (all.isEmpty()) GONE else VISIBLE
        count.text = context.getString(R.string.count_done_of_total, all.count { it.done }, all.size)
    }

    /** Seven days, oldest first, ending on the day shown. Null is a day the habit was not on the list. */
    private fun marks(habit: Habit): List<Boolean?> {
        val marks = try {
            app.store?.marks(habit, today, 7, day)
        } catch (_: IOException) {
            null
        }
        // A week that can't be read shows no marks: a ring would say a day was left open.
        return marks?.map { if (it == 'x') true else if (it == 'o') false else null } ?: List(7) { null }
    }

    // Back means "Not now" in the takeover. The activity handles its own.

    private var back: Any? = null

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        if (notNow != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val callback = OnBackInvokedCallback { notNow.invoke() }
            findOnBackInvokedDispatcher()
                ?.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, callback)
            back = callback
        }
    }

    override fun onDetachedFromWindow() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            (back as? OnBackInvokedCallback)?.let { findOnBackInvokedDispatcher()?.unregisterOnBackInvokedCallback(it) }
            back = null
        }
        super.onDetachedFromWindow()
    }

    @SuppressLint("GestureBackNavigation") // Only Android 12 and older still send Back as a key.
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (notNow != null && event.keyCode == KeyEvent.KEYCODE_BACK) {
            if (event.action == KeyEvent.ACTION_UP) {
                notNow.invoke()
            }
            return true
        }
        return super.dispatchKeyEvent(event)
    }
}

/** One habit. The whole row is the target, and a screen reader hears it as one checkbox. */
private class HabitRow(context: Context, item: Item, marks: List<Boolean?>?) : LinearLayout(context) {
    val habit = item.habit
    private val mark = Mark(context, item.done)
    private val name = context.label(habit.name)
    private val why = habit.why?.let { context.label(it, SMALL, Ash.INK2) }
    private val dots = marks?.let { WeekDots(context, it) }

    var done = item.done
        set(value) {
            field = value
            mark.set(value)
            color()
        }

    var week: List<Boolean?>?
        get() = dots?.marks
        set(value) {
            if (value != null) {
                dots?.marks = value
                describe()
            }
        }

    init {
        // With a why under the name, the ring and what is on the right stay beside the name.
        gravity = if (why == null) Gravity.CENTER_VERTICAL else Gravity.TOP
        minimumHeight = dp(48)
        setPadding(0, dp(8), 0, dp(8))
        fun beside(height: Int) = if (why == null) 0 else maxOf(0, (name.lineHeight - height) / 2)
        addView(mark, LayoutParams(dp(22), dp(22)).apply { topMargin = beside(dp(22)) })
        val words = if (why == null) name else LinearLayout(context).apply {
            orientation = VERTICAL
            addView(name, LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            // Only once the name is in: Android refuses the index of a view that is not there.
            baselineAlignedChildIndex = 0
            addView(why, LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(2) })
        }
        addView(words, LayoutParams(0, WRAP_CONTENT, 1f).apply { marginStart = dp(14) })
        val minute = habit.minute
        if (dots != null) {
            addView(dots, LayoutParams(dp(7 * 8 + 6 * 5), dp(8)).apply {
                marginStart = dp(12)
                topMargin = beside(dp(8))
            })
        } else if (minute != null) {
            val time = context.label(ListText.clock(minute), SMALL, Ash.INK2).apply { fontFeatureSettings = "tnum" }
            addView(time, LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply { marginStart = dp(12) })
        }
        for (index in 0 until childCount) {
            getChildAt(index).importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        }
        color()
        describe()
    }

    private fun color() {
        name.setTextColor(if (done) Ash.INK3 else Ash.INK)
        why?.setTextColor(if (done) Ash.INK3 else Ash.INK2)
    }

    private fun describe() {
        val second = dots?.let { context.getString(R.string.cd_seven_day_marks, it.marks.count { mark -> mark == true }) }
            ?: habit.minute?.let { ListText.clock(it) }
        val words = listOfNotNull(habit.name, habit.why).joinToString(", ")
        contentDescription =
            if (second == null) words else context.getString(R.string.cd_row_with_time, words, second)
    }

    override fun onInitializeAccessibilityNodeInfo(info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(info)
        info.className = "android.widget.CheckBox"
        info.isCheckable = true
        @Suppress("DEPRECATION")
        info.isChecked = done
    }
}

/** A ring when open, a filled circle with a tick when done. */
private class Mark(context: Context, done: Boolean) : View(context) {
    private var fill = if (done) 1f else 0f
    private var fade: ValueAnimator? = null
    private val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        color = Ash.INK3
    }
    private val disc = Paint(Paint.ANTI_ALIAS_FLAG)
    private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }
    private val tick = Path()

    fun set(done: Boolean) {
        fade?.cancel()
        fade = ValueAnimator.ofFloat(fill, if (done) 1f else 0f).apply {
            duration = 120
            addUpdateListener {
                fill = it.animatedValue as Float
                invalidate()
            }
            start()
        }
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        ring.strokeWidth = w * 1.5f / 22
        line.strokeWidth = w * 2f / 22
        tick.reset()
        tick.moveTo(w * 0.29f, h * 0.52f)
        tick.lineTo(w * 0.44f, h * 0.67f)
        tick.lineTo(w * 0.72f, h * 0.36f)
    }

    override fun onDraw(canvas: Canvas) {
        val middle = width / 2f
        canvas.drawCircle(middle, middle, middle - ring.strokeWidth / 2, ring)
        if (fill > 0f) {
            val alpha = (fill * 255).toInt()
            disc.color = Ash.INK
            disc.alpha = alpha
            line.color = Ash.BG
            line.alpha = alpha
            canvas.drawCircle(middle, middle, middle, disc)
            canvas.drawPath(tick, line)
        }
    }
}

/** Seven days, oldest first. A missed day is an empty ring and nothing more (D12). */
private class WeekDots(context: Context, marks: List<Boolean?>) : View(context) {
    var marks = marks
        set(value) {
            field = value
            invalidate()
        }
    private val disc = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Ash.INK }
    private val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = dp(3) / 2f
        color = Ash.INK3
    }

    override fun onDraw(canvas: Canvas) {
        val radius = height / 2f
        for ((index, done) in marks.withIndex()) {
            val x = radius + index * dp(13)
            when (done) {
                true -> canvas.drawCircle(x, radius, radius, disc)
                false -> canvas.drawCircle(x, radius, radius - ring.strokeWidth / 2, ring)
                null -> Unit
            }
        }
    }
}

/** Puts buttons side by side, and on a new line when large text leaves no room. */
private class Flow(context: Context, private val gap: Int) : android.view.ViewGroup(context) {
    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val width = MeasureSpec.getSize(widthMeasureSpec)
        measureChildren(MeasureSpec.makeMeasureSpec(width, MeasureSpec.AT_MOST), MeasureSpec.UNSPECIFIED)
        setMeasuredDimension(width, place(width) { _, _, _ -> })
    }

    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        val rtl = layoutDirection == LAYOUT_DIRECTION_RTL
        place(width) { child, x, y ->
            val left = if (rtl) width - x - child.measuredWidth else x
            child.layout(left, y, left + child.measuredWidth, y + child.measuredHeight)
        }
    }

    /** Returns the height used. */
    private fun place(width: Int, put: (View, Int, Int) -> Unit): Int {
        var x = 0
        var y = 0
        var line = 0
        for (index in 0 until childCount) {
            val child = getChildAt(index)
            if (child.visibility == GONE) {
                continue
            }
            if (x > 0 && x + child.measuredWidth > width) {
                x = 0
                y += line
                line = 0
            }
            put(child, x, y)
            x += child.measuredWidth + gap
            line = maxOf(line, child.measuredHeight)
        }
        return y + line
    }
}
