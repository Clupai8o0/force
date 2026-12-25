package com.clupai.force

import android.app.AlertDialog
import android.app.TimePickerDialog
import android.content.Context
import android.text.format.DateFormat
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch
import com.clupai.force.core.ListText
import com.clupai.force.core.Settings
import java.io.IOException

class SettingsScreen(
    context: Context,
    private val app: ForceApp,
    private val isAllowed: () -> Boolean,
    private val permission: () -> Unit,
    done: () -> Unit,
) : Page(context) {
    private val rows = LinearLayout(context).apply { orientation = VERTICAL }
    private val message = messageLine()

    init {
        add(ScrollView(context).apply { addView(rows, MATCH_PARENT, WRAP_CONTENT) }, weight = 1f)
        add(message, top = 12)
        add(context.wideButton(context.getText(R.string.action_done), press = done), top = 12)
        refresh()
    }

    fun refresh() {
        val settings = app.store?.settings ?: Settings()
        rows.removeAllViews()
        put(context.label(context.getText(R.string.settings_title), TITLE, bold = true).apply {
            isAccessibilityHeading = true
        })
        put(context.label(context.getText(R.string.settings_subtitle), color = Ash.INK2), top = 4)
        put(switch(R.string.settings_first, settings.first) { on -> change { it.copy(first = on) } }, top = 16)
        put(switch(R.string.settings_every, settings.every) { on -> change { it.copy(every = on) } })
        put(context.label(context.getText(R.string.settings_set_times), color = Ash.INK2), top = 20)
        for (minute in settings.times) {
            put(time(minute))
        }
        put(context.quietButton(context.getText(R.string.action_add_time)) { addTime(settings.times) })
        put(value(R.string.settings_day_start, ListText.clock(settings.dayStart)) { pickDayStart(settings) }, top = 20)
        val state = context.getString(if (isAllowed()) R.string.state_on else R.string.state_off)
        put(value(R.string.settings_permission, state, permission), top = 20)
    }

    private fun put(view: View, top: Int = 0) {
        rows.addView(view, LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(top) })
    }

    private fun change(edit: (Settings) -> Settings) {
        val store = app.store
        if (store == null) {
            message.say(R.string.error_read_list)
            return
        }
        try {
            store.save(edit(store.settings))
            message.say(null)
        } catch (_: IOException) {
            message.say(R.string.error_save_settings)
        }
        // After the switch has finished handling its own tap.
        post(::refresh)
        app.onChange()
    }

    private fun switch(words: Int, on: Boolean, changed: (Boolean) -> Unit) = Switch(context).apply {
        setText(words)
        setTextSize(TypedValue.COMPLEX_UNIT_SP, BODY)
        setTextColor(Ash.INK)
        minHeight = dp(48)
        isChecked = on
        setOnCheckedChangeListener { _, value -> changed(value) }
    }

    /** A row with its value at the right edge. */
    private fun value(words: Int, value: String, press: () -> Unit) = LinearLayout(context).apply {
        gravity = Gravity.CENTER_VERTICAL
        minimumHeight = dp(48)
        background = context.pressable(null)
        addView(context.label(context.getText(words)), LayoutParams(0, WRAP_CONTENT, 1f))
        addView(
            context.label(value, color = Ash.INK2).apply { fontFeatureSettings = "tnum" },
            LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply { marginStart = dp(12) },
        )
        contentDescription = context.getString(R.string.settings_value, context.getString(words), value)
        setOnClickListener { press() }
    }

    private fun time(minute: Int) = LinearLayout(context).apply {
        gravity = Gravity.CENTER_VERTICAL
        val clock = ListText.clock(minute)
        val change = context.quietButton(clock) {
            pickTime(minute) { new -> change { it.copy(times = (it.times - minute + new).distinct().sorted()) } }
        }
        change.setTextColor(Ash.INK)
        change.fontFeatureSettings = "tnum"
        addView(change, LayoutParams(0, WRAP_CONTENT, 1f))
        val remove = context.quietButton(context.getText(R.string.action_remove)) {
            change { it.copy(times = it.times - minute) }
        }
        remove.contentDescription = context.getString(R.string.cd_remove_time, clock)
        addView(remove)
    }

    /** Starts from 21:00 and steps back an hour until it finds a free one. */
    private fun addTime(taken: List<Int>) {
        val start = (0 until 24).map { (21 - it + 24) % 24 * 60 }.firstOrNull { it !in taken } ?: return
        pickTime(start) { new -> change { it.copy(times = (it.times + new).distinct().sorted()) } }
    }

    private fun pickTime(minute: Int, picked: (Int) -> Unit) {
        TimePickerDialog(
            context,
            { _, hour, minuteOfHour -> picked(hour * 60 + minuteOfHour) },
            minute / 60,
            minute % 60,
            DateFormat.is24HourFormat(context),
        ).show()
    }

    private fun pickDayStart(settings: Settings) {
        val hours = Array(12) { ListText.clock(it * 60) }
        AlertDialog.Builder(context)
            .setTitle(R.string.settings_day_start)
            .setSingleChoiceItems(hours, settings.dayStart / 60) { dialog, hour ->
                change { it.copy(dayStart = hour * 60) }
                dialog.dismiss()
            }
            .show()
    }
}

/** Says what the permission is for before Android's own page opens. */
class ExplainScreen(context: Context, carryOn: () -> Unit, notNow: () -> Unit) : Page(context) {
    init {
        add(context.label(context.getText(R.string.settings_permission), TITLE, bold = true).apply {
            isAccessibilityHeading = true
        })
        val words = context.label(context.getText(R.string.explain_permission), color = Ash.INK2)
        words.setLineSpacing(dp(4).toFloat(), 1f)
        add(ScrollView(context).apply { addView(words) }, top = 12, weight = 1f)
        add(context.wideButton(context.getText(R.string.action_continue), filled = true, press = carryOn), top = 12)
        add(context.wideButton(context.getText(R.string.action_not_now), press = notNow), top = 12)
    }
}
