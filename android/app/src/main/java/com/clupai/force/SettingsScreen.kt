package com.clupai.force

import android.app.AlertDialog
import android.app.NotificationManager
import android.app.TimePickerDialog
import android.content.Context
import android.content.Intent
import android.provider.Settings as Android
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
    stepAside: () -> Unit,
    done: () -> Unit,
) : Page(context) {
    private val rows = LinearLayout(context).apply { orientation = VERTICAL }
    private val first = switch(R.string.settings_first, { it.first }) { on -> copy(first = on) }
    private val every = switch(R.string.settings_every, { it.every }) { on -> copy(every = on) }
    private val times = LinearLayout(context).apply { orientation = VERTICAL }
    private val dayStart = ValueRow(context, R.string.settings_day_start, ::pickDayStart)
    private val covers = ValueRow(context, R.string.settings_permission, permission)
    private val calls = ValueRow(context, R.string.settings_calls, stepAside)
    private val remind = switch(R.string.settings_remind, { it.remind }) { on -> copy(remind = on) }
    private val pin = switch(R.string.settings_pin, { it.pin }) { on -> copy(pin = on) }
    private val nudge = switch(R.string.settings_nudge, { it.nudge }) { on -> copy(nudge = on) }
    private val notify = context.quietButton(context.getText(R.string.settings_allow_notices), ::openNotices)
    private val message = messageLine()
    private val settings get() = app.store?.settings ?: Settings()

    init {
        put(context.label(context.getText(R.string.settings_title), TITLE, bold = true).apply {
            isAccessibilityHeading = true
        })
        put(context.label(context.getText(R.string.settings_subtitle), color = Ash.INK2), top = 4)
        put(first, top = 16)
        put(every)
        put(context.label(context.getText(R.string.settings_set_times), color = Ash.INK2), top = 20)
        put(times)
        put(context.quietButton(context.getText(R.string.action_add_time), ::addTime))
        put(context.label(context.getText(R.string.settings_notices), color = Ash.INK2), top = 20)
        put(remind)
        put(pin)
        put(notify)
        put(nudge, top = 20)
        put(dayStart)
        put(covers, top = 20)
        put(calls)
        add(ScrollView(context).apply { addView(rows, MATCH_PARENT, WRAP_CONTENT) }, weight = 1f)
        add(message, top = 12)
        add(context.wideButton(context.getText(R.string.action_done), press = done), top = 12)
        refresh()
    }

    /** Changes only what is different, so a screen reader keeps its place. */
    fun refresh() {
        val settings = settings
        first.isChecked = settings.first
        every.isChecked = settings.every
        if (times.tag != settings.times) {
            times.tag = settings.times
            times.removeAllViews()
            for (minute in settings.times) {
                times.addView(time(minute), LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            }
        }
        remind.isChecked = settings.remind
        pin.isChecked = settings.pin
        nudge.isChecked = settings.nudge
        val isBlocked = !context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()
        notify.visibility = if (isBlocked && (settings.remind || settings.pin)) VISIBLE else GONE
        dayStart.say(ListText.clock(settings.dayStart))
        covers.say(context.getString(if (isAllowed()) R.string.state_on else R.string.state_off))
        calls.say(context.getString(if (context.seesCalls()) R.string.state_on else R.string.state_off))
    }

    private fun openNotices() {
        context.openPage(
            Intent(Android.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Android.EXTRA_APP_PACKAGE, context.packageName),
        )
    }

    private fun put(view: View, top: Int = 0) {
        rows.addView(view, LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(top) })
    }

    private fun change(edit: Settings.() -> Settings) {
        val store = app.store
        if (store == null) {
            message.say(R.string.error_read_list)
        } else {
            try {
                store.save(store.settings.edit())
                message.say(null)
            } catch (_: IOException) {
                message.say(R.string.error_save_settings)
            }
        }
        refresh()
        app.changed()
    }

    private fun switch(words: Int, value: (Settings) -> Boolean, changed: Settings.(Boolean) -> Settings) =
        Switch(context).apply {
            setText(words)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, BODY)
            setTextColor(Ash.INK)
            minHeight = dp(48)
            setOnCheckedChangeListener { _, on ->
                // Not when `refresh` is what moved it.
                if (on != value(settings)) {
                    change { changed(on) }
                }
            }
        }

    private fun time(minute: Int) = LinearLayout(context).apply {
        gravity = Gravity.CENTER_VERTICAL
        val clock = ListText.clock(minute)
        val change = context.quietButton(clock) {
            pickTime(minute) { new -> change { copy(times = (times - minute + new).distinct().sorted()) } }
        }
        change.setTextColor(Ash.INK)
        change.fontFeatureSettings = "tnum"
        addView(change, LayoutParams(0, WRAP_CONTENT, 1f))
        val remove = context.quietButton(context.getText(R.string.action_remove)) {
            change { copy(times = times - minute) }
        }
        remove.contentDescription = context.getString(R.string.cd_remove_time, clock)
        addView(remove)
    }

    /** Starts from 21:00 and steps back an hour until it finds a free one. */
    private fun addTime() {
        val taken = settings.times
        val start = (0 until 24).map { (21 - it + 24) % 24 * 60 }.firstOrNull { it !in taken } ?: return
        pickTime(start) { new -> change { copy(times = (times + new).distinct().sorted()) } }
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

    private fun pickDayStart() {
        val hours = Array(12) { ListText.clock(it * 60) }
        AlertDialog.Builder(context)
            .setTitle(R.string.settings_day_start)
            .setSingleChoiceItems(hours, settings.dayStart / 60) { dialog, hour ->
                change { copy(dayStart = hour * 60) }
                dialog.dismiss()
            }
            .show()
    }
}

/** A row with its value at the right edge. */
private class ValueRow(context: Context, words: Int, press: () -> Unit) : LinearLayout(context) {
    private val words = context.getString(words)
    private val value = context.label("", color = Ash.INK2).apply { fontFeatureSettings = "tnum" }

    init {
        gravity = Gravity.CENTER_VERTICAL
        minimumHeight = dp(48)
        background = context.pressable(null)
        addView(context.label(this.words), LayoutParams(0, WRAP_CONTENT, 1f))
        addView(value, LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply { marginStart = dp(12) })
        setOnClickListener { press() }
    }

    fun say(words: String) {
        value.text = words
        contentDescription = context.getString(R.string.settings_value, this.words, words)
    }
}

/** Says what the permission is for before Android's own page opens. */
class ExplainScreen(context: Context, title: Int, words: Int, carryOn: () -> Unit, notNow: () -> Unit) :
    Page(context) {
    init {
        add(context.label(context.getText(title), TITLE, bold = true).apply {
            isAccessibilityHeading = true
        })
        val body = context.label(context.getText(words), color = Ash.INK2)
        body.setLineSpacing(dp(4).toFloat(), 1f)
        add(ScrollView(context).apply { addView(body) }, top = 12, weight = 1f)
        add(context.wideButton(context.getText(R.string.action_continue), filled = true, press = carryOn), top = 12)
        add(context.wideButton(context.getText(R.string.action_not_now), press = notNow), top = 12)
    }
}
