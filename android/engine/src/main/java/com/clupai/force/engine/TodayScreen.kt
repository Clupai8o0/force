package com.clupai.force.engine

import android.content.Context
import android.graphics.Rect
import android.text.InputType
import android.text.format.DateFormat
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.LinearLayout
import com.clupai.force.Ash
import com.clupai.force.HEADING
import com.clupai.force.dp
import com.clupai.force.label
import com.clupai.force.pressable
import com.clupai.force.quietButton
import com.clupai.force.wideButton
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale

internal class TodayScreen(
    context: Context,
    private val app: EngineApp,
    review: (Int) -> Unit,
    sent: () -> Unit,
    settings: () -> Unit,
) : EnginePage(context) {
    private val weekday = context.label("", HEADING, bold = true).apply { isAccessibilityHeading = true }
    private val date = context.label("", color = Ash.INK2)
    private val missing = context.label("", 20f)
    private val line = AnswerView(context, app, "line") { app.desk.again(null) }
    private val reviews = pair(
        context.wideButton(context.getText(R.string.last_7_days)) { review(7) },
        context.wideButton(context.getText(R.string.last_28_days)) { review(28) },
    )
    private val talk = LinearLayout(context).apply { orientation = VERTICAL }
    private var revealLatest = false
    private val asking = context.label(context.getText(R.string.asking), color = Ash.INK2)
    private val question = box(InputType.TYPE_TEXT_FLAG_MULTI_LINE or InputType.TYPE_TEXT_FLAG_CAP_SENTENCES).apply {
        gravity = Gravity.TOP or Gravity.START
        maxLines = 5
        setHint(R.string.ask_hint)
    }
    private val ask = context.wideButton(context.getText(R.string.action_ask), filled = true) {
        // The box keeps the words until they are sent. With no list to read then, nothing is.
        val words = question.text.toString()
        app.desk.ask(words) {
            // Words written since the tap were not sent, so they stay.
            if (question.text.toString() == words) {
                question.text.clear()
            }
        }
    }
    private val links = pair(
        context.quietButton(context.getText(R.string.what_is_sent), sent).apply { background = context.pressable(null) },
        context.quietButton(context.getText(R.string.action_settings), settings).apply {
            gravity = Gravity.CENTER_VERTICAL or Gravity.END
            background = context.pressable(null)
        },
    )

    init {
        put(weekday)
        put(date)
        put(missing, top = 24)
        put(line, top = 24)
        put(reviews, top = 24)
        put(talk)
        put(asking, top = 16)
        put(question, top = 20)
        put(ask, top = 12)
        put(links, top = 8)
    }

    private fun pair(left: View, right: View) = LinearLayout(context).apply {
        addView(left, LayoutParams(0, WRAP_CONTENT, 1f).apply { marginEnd = dp(12) })
        addView(right, LayoutParams(0, WRAP_CONTENT, 1f))
    }

    override fun refresh() {
        val listed = app.desk.listed
        val shown = (listed as? Listed.Has)?.record?.today?.let(LocalDate::parse) ?: usualDay(LocalDateTime.now())
        val locale = Locale.getDefault()
        weekday.text = shown.dayOfWeek.getDisplayName(TextStyle.FULL_STANDALONE, locale)
        date.text = shown.format(DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, "dMMMM"), locale))
        links.visibility = if (listed == null) GONE else VISIBLE
        missing.say(when (listed) {
            Listed.NoList -> R.string.no_list
            Listed.NotFound -> R.string.not_found
            Listed.Unreadable -> R.string.unreadable
            is Listed.Has, null -> null
        })
        for (part in listOf(line, reviews, talk, question, ask)) {
            part.visibility = if (listed is Listed.Has) VISIBLE else GONE
        }
        asking.visibility = if (listed is Listed.Has && app.desk.talking) VISIBLE else GONE
        if (listed is Listed.Has) {
            line.show(app.desk.line)
            showTalk()
        }
    }

    /** Append only. Scrolling to the new words must leave the cursor in the box. */
    private fun showTalk() {
        val entries = app.desk.talk
        if (entries.size == talk.childCount) {
            return
        }
        for (index in talk.childCount until entries.size) {
            val view = when (val entry = entries[index]) {
                is Entry.Yours -> context.label(entry.text, color = Ash.INK2)
                is Entry.Back -> AnswerView(context, app, "talk").apply { show(Place.Words(entry.answer)) }
            }
            talk.addView(view, LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(16) })
        }
        revealLatest = true
    }

    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        super.onLayout(changed, l, t, r, b)
        if (revealLatest && talk.visibility == VISIBLE) {
            revealLatest = false
            val newest = talk.getChildAt(talk.childCount - 1)
            val bottom = if (asking.visibility == VISIBLE) asking.bottom - talk.top else talk.height
            talk.requestRectangleOnScreen(Rect(0, newest.top, talk.width, bottom), true)
        }
    }
}
