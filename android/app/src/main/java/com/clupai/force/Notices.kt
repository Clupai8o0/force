package com.clupai.force

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import com.clupai.force.core.Day
import com.clupai.force.core.Habit
import com.clupai.force.core.Item
import com.clupai.force.core.ListText
import java.io.IOException
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/**
 * The reminders and the list kept in sight (D30). [match] makes them agree with the files and the clock,
 * the way the takeover does, so it can run after any change and any number of times.
 */
class Notices(private val app: ForceApp) {
    private val notices = app.getSystemService(NotificationManager::class.java)
    private val alarms = app.getSystemService(AlarmManager::class.java)

    init {
        notices.createNotificationChannels(
            listOf(
                NotificationChannel(REMIND, app.getString(R.string.channel_remind), NotificationManager.IMPORTANCE_DEFAULT),
                NotificationChannel(LIST, app.getString(R.string.channel_list), NotificationManager.IMPORTANCE_LOW)
                    .apply { setShowBadge(false) },
            ),
        )
    }

    /**
     * With no list to read, whatever is there stays: a failed read is not a finished list.
     * [alarmRang]: the alarm that was set is used up.
     */
    fun match(alarmRang: Boolean = false) {
        val today = app.now().day
        val items = try {
            app.store?.items(today)
        } catch (_: IOException) {
            null
        } ?: return
        val open = items.filter { !it.done }
        tidy(today, open)
        showList(today, open)
        setAlarm(alarmRang)
    }

    /** Takes down reminders that are ticked, renamed, moved, off the list or from another day. */
    private fun tidy(today: String, open: List<Item>) {
        val remind = app.store?.settings?.remind == true
        val wanted = if (remind) open.associate { tag(today, it.habit) to it.habit.name } else emptyMap()
        for (shown in notices.activeNotifications) {
            val name = shown.notification.extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()
            if (shown.id == REMINDER_ID && (name == null || wanted[shown.tag] != name)) {
                notices.cancel(shown.tag, REMINDER_ID)
            }
        }
    }

    // The list

    private fun showList(today: String, open: List<Item>) {
        if (app.store?.settings?.pin != true || open.isEmpty()) {
            notices.cancel(LIST_ID)
            return
        }
        val rows = RemoteViews(app.packageName, R.layout.notice_list)
        for (item in open.take(ROWS)) {
            rows.addView(R.id.notice_rows, row(today, item.habit))
        }
        if (open.size > ROWS) {
            val more = RemoteViews(app.packageName, R.layout.notice_more)
            more.setTextViewText(R.id.notice_more, app.getString(R.string.notice_more, open.size - ROWS))
            rows.addView(R.id.notice_rows, more)
        }
        val notice = Notification.Builder(app, LIST)
            .setSmallIcon(R.drawable.ic_ring)
            .setContentTitle(app.getString(R.string.notice_left, open.size))
            .setContentText(open.joinToString(", ") { it.habit.name })
            .setStyle(Notification.DecoratedCustomViewStyle())
            .setCustomBigContentView(rows)
            .setContentIntent(openApp())
            .setCategory(Notification.CATEGORY_STATUS)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .build()
        notices.notify(LIST_ID, notice)
    }

    private fun row(day: String, habit: Habit) = RemoteViews(app.packageName, R.layout.notice_row).apply {
        val time = habit.minute?.let(ListText::clock)
        setTextViewText(R.id.notice_name, habit.name)
        setTextViewText(R.id.notice_time, time)
        setViewVisibility(R.id.notice_time, if (time == null) View.GONE else View.VISIBLE)
        setContentDescription(R.id.notice_row, app.getString(R.string.cd_tick, habit.name))
        setOnClickPendingIntent(R.id.notice_row, tick(day, habit.id))
    }

    // Reminders

    /** Says what came due from [minute] until now. Both are counted from the start of [day]. */
    fun remind(day: String, minute: Int) {
        val now = app.now()
        val store = app.store ?: return
        if (!store.settings.remind || day != now.day) {
            return
        }
        val items = try {
            store.items(day)
        } catch (_: IOException) {
            return
        }
        for (item in items.filter { !it.done }) {
            val at = item.habit.minute?.let { Day.dayMinute(it, store.settings.dayStart) } ?: continue
            if (at in minute..now.dayMinute) {
                show(day, item.habit)
            }
        }
    }

    private fun show(day: String, habit: Habit) {
        val done = Notification.Action.Builder(null, app.getString(R.string.action_done), tick(day, habit.id)).build()
        val notice = Notification.Builder(app, REMIND)
            .setSmallIcon(R.drawable.ic_ring)
            .setContentTitle(habit.name)
            .setContentIntent(openApp())
            .setCategory(Notification.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .addAction(done)
            .build()
        notices.notify(tag(day, habit), REMINDER_ID, notice)
    }

    /**
     * One alarm: the next reminder, or the new day, when the list comes back. The next one is always
     * later than now, so nothing is said twice.
     */
    @SuppressLint("MissingPermission", "ScheduleExactAlarm") // The manifest has the permission each version wants.
    private fun setAlarm(alarmRang: Boolean) {
        val store = app.store ?: return
        val now = app.now()
        val next = try {
            store.reminders(now, 1).firstOrNull()
        } catch (_: IOException) {
            // The alarm already set may still be right, so it stays.
            if (!alarmRang) {
                return
            }
            null
        }
        val start = store.settings.dayStart
        val newDay = Day.adding(1, now.day)
        val reminder = next?.let { epoch(it.date, it.minute) }
        val dayEnds = if (store.settings.pin || store.settings.remind) epoch(newDay, start) else null
        val at = listOfNotNull(reminder, dayEnds).minOrNull()
        val intent = Intent(app, NoticeReceiver::class.java).setAction(ACTION_ALARM)
        if (next != null && at == reminder) {
            intent.putExtra(DAY, next.day).putExtra(MINUTE, Day.dayMinute(next.minute, start))
        }
        val alarm = PendingIntent.getBroadcast(app, 0, intent, FLAGS)
        if (at == null) {
            alarms.cancel(alarm)
        } else if (alarms.canScheduleExactAlarms()) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm)
        } else {
            // Android 12 lets people switch exact alarms off. Then it comes a little late.
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm)
        }
    }

    private fun epoch(date: String, minute: Int): Long {
        val at = LocalDate.parse(date).atTime(minute / 60, minute % 60).atZone(ZoneId.systemDefault())
        // The night the clocks go back an hour comes twice, and the first one may be over.
        val next = if (at.toInstant().isAfter(Instant.now())) at else at.withLaterOffsetAtOverlap()
        return next.toInstant().toEpochMilli()
    }

    // Taps

    private fun openApp(): PendingIntent =
        PendingIntent.getActivity(app, 0, Intent(app, MainActivity::class.java), FLAGS)

    /** The address keeps one habit's tap apart from another's. */
    private fun tick(day: String, id: String): PendingIntent {
        val intent = Intent(app, NoticeReceiver::class.java).setAction(ACTION_TICK)
            .setData(Uri.Builder().scheme("force").appendPath(day).appendPath(id).build())
        return PendingIntent.getBroadcast(app, 0, intent, FLAGS)
    }

    private fun tag(day: String, habit: Habit) = "$day/${habit.id}/${habit.minute}"

    companion object {
        const val ACTION_ALARM = "com.clupai.force.ALARM"
        const val ACTION_TICK = "com.clupai.force.TICK"
        const val DAY = "day"
        const val MINUTE = "minute"
        private const val REMIND = "remind"
        private const val LIST = "list"
        private const val LIST_ID = 1
        private const val REMINDER_ID = 2
        private const val ROWS = 4
        private const val FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    }
}

/** Alarms, taps on a notification, and the times Android forgets the alarm or the clock moves. */
class NoticeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext as ForceApp
        when (intent.action) {
            Notices.ACTION_ALARM -> {
                val day = intent.getStringExtra(Notices.DAY)
                if (day != null) {
                    app.notices.remind(day, intent.getIntExtra(Notices.MINUTE, 0))
                }
                app.notices.match(alarmRang = true)
            }
            Notices.ACTION_TICK -> {
                val parts = intent.data?.pathSegments.orEmpty()
                if (parts.size == 2) {
                    tick(app, parts[0], parts[1])
                }
            }
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED, Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED, AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED ->
                app.notices.match()
        }
    }

    private fun tick(app: ForceApp, day: String, id: String) {
        try {
            app.store?.tick(id, day, true, app.now().epoch)
        } catch (_: IOException) {
            // It stays on the list, still open.
        }
        app.changed()
    }
}
