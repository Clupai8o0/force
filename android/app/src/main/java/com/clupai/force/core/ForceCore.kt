package com.clupai.force.core

import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.RandomAccessFile
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.security.SecureRandom
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale

data class Moment(val day: String, val dayMinute: Int, val epoch: Long) {
    companion object {
        fun at(instant: Instant, zone: ZoneId, dayStart: Int): Moment {
            val local = instant.atZone(zone)
            val clockMinute = local.hour * 60 + local.minute
            val day = if (clockMinute < dayStart) local.toLocalDate().minusDays(1) else local.toLocalDate()
            return Moment(day.toString(), Day.dayMinute(clockMinute, dayStart), instant.epochSecond)
        }
    }
}

object Day {
    fun weekday(day: String): Int? = try {
        LocalDate.parse(day).dayOfWeek.value - 1
    } catch (_: RuntimeException) {
        null
    }

    fun adding(days: Int, day: String): String = LocalDate.parse(day).plusDays(days.toLong()).toString()

    fun dayMinute(clock: Int, dayStart: Int): Int = Math.floorMod(clock - dayStart, 1440)
}

data class RecordRow(val id: String, val name: String, val marks: String, val since: String?, val ended: String?)

data class Habit(
    val id: String,
    val name: String,
    val days: String,
    val minute: Int?,
    val created: String,
    val ended: String?,
    val since: String? = null,
    val why: String? = null,
) {
    fun applies(day: String): Boolean {
        val weekday = Day.weekday(day) ?: return false
        return created <= day && (ended == null || day < ended) &&
            days.length == 7 && days[weekday] == '1'
    }

    fun counts(day: String, today: String, ticked: Boolean): Boolean =
        if (since == null || day >= since || day >= today) applies(day)
        else created <= day && (ended == null || day < ended) && ticked

    /** [count] days ending on [until], the day shown, as they look from [today]. */
    fun marks(today: String, count: Int, until: String = today, isDone: (String) -> Boolean): String =
        if (count <= 0) "" else (count - 1 downTo 0).joinToString("") { offset ->
            val day = Day.adding(-offset, until)
            val ticked = isDone(day)
            if (!counts(day, today, ticked)) "-" else if (ticked) "x" else "o"
        }

    companion object {
        fun record(
            habits: List<Habit>, today: String, count: Int, isDone: (id: String, day: String) -> Boolean,
        ): List<RecordRow> = habits.mapNotNull { habit ->
            val marks = habit.marks(today, count) { day -> isDone(habit.id, day) }
            if (habit.ended != null && habit.ended <= today && marks.all { it == '-' }) {
                null
            } else {
                RecordRow(habit.id, habit.name, marks, habit.since, habit.ended)
            }
        }

        fun ordered(habits: List<Habit>, dayStart: Int): List<Habit> = habits.withIndex()
            .sortedWith(compareBy<IndexedValue<Habit>> { it.value.minute == null }
                .thenBy { it.value.minute?.let { minute -> Day.dayMinute(minute, dayStart) } ?: 0 }
                .thenBy { it.index })
            .map { it.value }

        /**
         * The list of [day] as it looks from [today]: an earlier day holds what counted on it (D35).
         * [keep] is the rows a screen already shows for that day. They stay as if ticked, so a tick taken
         * off by mistake can be put back.
         */
        fun listed(
            habits: List<Habit>,
            day: String,
            today: String,
            dayStart: Int,
            keep: Set<String> = emptySet(),
            isDone: (String) -> Boolean,
        ): List<Habit> = ordered(habits.filter { it.counts(day, today, it.id in keep || isDone(it.id)) }, dayStart)

        fun leftOpen(
            habits: List<Habit>,
            today: String,
            dayStart: Int,
            nudge: Boolean = true,
            isDone: (String, String) -> Boolean,
        ): List<Habit> = if (!nudge) emptyList() else ordered(habits.filter { habit ->
            if (!habit.applies(today) || isDone(habit.id, today)) {
                return@filter false
            }
            for (offset in 1..7) {
                val day = Day.adding(-offset, today)
                val ticked = isDone(habit.id, day)
                if (habit.counts(day, today, ticked)) {
                    return@filter !ticked
                }
            }
            false
        }, dayStart)
    }
}

internal fun parseHabitLine(line: String): Habit? {
    val fields = line.split('\t')
    if (fields.size < 6 || fields[0].isEmpty() || fields[1].length != 7 ||
        fields[1].any { it != '0' && it != '1' }) return null
    val minute = fields[2].toIntOrNull()
    val ended = fields[4].takeIf { it != "-" }
    if ((fields[2] != "-" && minute !in 0..1439) || Day.weekday(fields[3]) == null ||
        (ended != null && Day.weekday(ended) == null)) return null
    val hasSince = fields.size >= 7 && (fields[5] == "-" || Day.weekday(fields[5]) != null)
    val since = fields.getOrNull(5)?.takeIf { hasSince && it != "-" }
    val name = fields.drop(if (hasSince) 6 else 5).joinToString("\t")
    if (name.isEmpty()) return null
    return Habit(fields[0], name, fields[1], minute, fields[3], ended, since)
}

internal fun habitLine(habit: Habit): String =
    "${habit.id}\t${habit.days}\t${habit.minute ?: "-"}\t${habit.created}\t${habit.ended ?: "-"}\t" +
        "${habit.since ?: "-"}\t${ListText.collapse(habit.name)}\n"

/** The goal and whys share the habits' one atomic file write. */
internal data class HabitFile(val habits: List<Habit>, val goal: String?) {
    val text: String
        get() = (goal?.let { "goal\t${ListText.collapse(it)}\n" } ?: "") + habits.joinToString("") { habit ->
            habitLine(habit) + (habit.why?.let { "why\t${habit.id}\t${ListText.collapse(it)}\n" } ?: "")
        }

    companion object {
        fun read(text: String): HabitFile {
            var goal: String? = null
            val whys = mutableMapOf<String, String>()
            val habits = mutableListOf<Habit>()
            for (line in text.split('\n')) {
                val fields = line.split('\t', limit = 3)
                when (fields[0]) {
                    "goal" -> fields.drop(1).joinToString("\t").takeIf { it.isNotEmpty() }?.let { goal = it }
                    "why" -> if (fields.size == 3 && fields[2].isNotEmpty()) {
                        whys[fields[1]] = fields[2]
                    }
                    else -> parseHabitLine(line)?.let { habits += it }
                }
            }
            return HabitFile(habits.map { it.copy(why = whys[it.id]) }, goal)
        }
    }
}

object ListText {
    data class Line(val name: String, val days: String, val minute: Int?, val why: String? = null)
    data class Document(val goal: String?, val lines: List<Line>)

    private val dayNames = listOf(
        listOf("mon", "monday"), listOf("tue", "tues", "tuesday"), listOf("wed", "weds", "wednesday"),
        listOf("thu", "thur", "thurs", "thursday"), listOf("fri", "friday"), listOf("sat", "saturday"),
        listOf("sun", "sunday"),
    )
    // Not \d: on Android that takes digits of every script, and those are not read (D31).
    private val timePattern = Regex("([0-9]{1,2})(?::([0-9]{2}))?(am|pm)?")
    private const val EVERY_DAY = "1111111"

    /** Null when there is no name on the line. */
    fun read(line: String): Line? {
        var value = collapse(line)
        if (isWord(value)) {
            return null
        }
        value = drop(value, *bullets)
        value = drop(value, *boxes)
        return split(value) ?: if (value.isEmpty()) null else Line(value, EVERY_DAY, null)
    }

    /** Every line break Unicode names. `lines()` knows only three, and text pasted from Notes can hold others. */
    private val lineBreak = Regex("\r\n|[\n\u000B\u000C\r\u0085\u2028\u2029]")

    private fun isWord(text: String): Boolean = text.startsWith(">") || text == "#" || text.startsWith("# ")

    /** Recognise the goal and whys before dropping a habit's leading mark. */
    fun readList(text: String): Document {
        val lines = mutableListOf<Line>()
        val goals = mutableListOf<String>()
        for (raw in text.split(lineBreak)) {
            val value = collapse(raw)
            if (isWord(value)) {
                val words = value.drop(1).trim()
                if (words.isEmpty()) {
                    continue
                }
                if (value.startsWith(">") && lines.isNotEmpty()) {
                    val prior = lines.last()
                    lines[lines.lastIndex] = prior.copy(why = listOfNotNull(prior.why, words).joinToString(" "))
                } else {
                    goals += words
                }
            } else {
                read(value)?.let { lines += it }
            }
        }
        return Document(goals.takeIf { it.isNotEmpty() }?.joinToString(" "), lines)
    }

    private val bullets = arrayOf("-", "*", "•")
    private val boxes = arrayOf("[ ]", "[x]", "[X]")

    /** The name and the schedule either side of the last `@`. Null when that is not what the text is. */
    private fun split(value: String): Line? {
        val at = value.lastIndexOf('@')
        if (at <= 0) {
            return null
        }
        val name = value.substring(0, at).trim()
        val schedule = schedule(value.substring(at + 1))
        return if (name.isNotEmpty() && schedule != null) Line(name, schedule.first, schedule.second) else null
    }

    /** Drops one leading mark and the space after it. */
    private fun drop(value: String, vararg marks: String): String {
        val mark = marks.firstOrNull { value == it || value.startsWith("$it ") } ?: return value
        return value.substring(mark.length).trimStart()
    }

    /** Null unless every part is understood. */
    private fun schedule(text: String): Pair<String, Int?>? {
        val parts = text.lowercase(Locale.ROOT).split(' ', ',').filter { it.isNotEmpty() }
        if (parts.isEmpty()) {
            return null
        }
        var minute: Int? = null
        val flags = BooleanArray(7)
        var index = 0
        while (index < parts.size) {
            val part = parts[index]
            if (part == "am" || part == "pm") {
                return null
            }
            if (index + 1 < parts.size && (parts[index + 1] == "am" || parts[index + 1] == "pm")) {
                val time = parseTime(part + parts[index + 1]) ?: return null
                if (minute != null) {
                    return null
                }
                minute = time
                index += 2
                continue
            }
            val time = parseTime(part)
            if (time != null) {
                if (minute != null) {
                    return null
                }
                minute = time
                index++
                continue
            }
            val days = parseDays(part) ?: return null
            for (day in days.indices) {
                flags[day] = flags[day] || days[day]
            }
            index++
        }
        val days = if (flags.none { it }) EVERY_DAY else flags.joinToString("") { if (it) "1" else "0" }
        return days to minute
    }

    fun write(line: Line): String {
        val name = collapse(line.name)
        val parts = mutableListOf<String>()
        if (line.days != "1111111" && line.days.length == 7) {
            parts += formatDays(line.days)
        }
        line.minute?.let { parts += clock(it) }
        // A name that would read as a name and a schedule gets a schedule of its own.
        if (parts.isEmpty() && split(name) != null) {
            parts += "daily"
        }
        val text = if (parts.isEmpty()) name else "$name @ ${parts.joinToString(" ")}"
        // Reading drops one mark, then one box, so a box in front keeps a name that starts with either.
        val isMarked = (bullets + boxes).any { name == it || name.startsWith("$it ") } || isWord(name)
        val habit = if (isMarked) "[ ] $text" else text
        return habit + (line.why?.let { "\n> ${collapse(it)}" } ?: "")
    }

    fun write(habits: List<Habit>, goal: String?): String {
        val lines = habits.filter { it.ended == null }.map { write(Line(it.name, it.days, it.minute, it.why)) }
        return (listOfNotNull(goal?.let { "# ${collapse(it)}" }) + lines).joinToString("\n")
    }

    fun clock(minute: Int): String = String.format(Locale.ROOT, "%02d:%02d", minute / 60, minute % 60)

    fun apply(text: String, habits: List<Habit>, today: String): List<Habit> {
        return apply(readList(text), habits, today)
    }

    fun apply(list: Document, habits: List<Habit>, today: String): List<Habit> {
        val uniqueLines = list.lines.distinctBy { it.copy(why = null) }
        val candidates = habits.filter { it.ended == null }
        val matches = arrayOfNulls<Habit>(uniqueLines.size)
        val used = mutableSetOf<String>()
        for (pass in 1..4) {
            for (index in uniqueLines.indices) {
                if (matches[index] != null) {
                    continue
                }
                val line = uniqueLines[index]
                val found = candidates.firstOrNull { habit ->
                    if (habit.id in used) {
                        false
                    } else {
                        when (pass) {
                            1 -> habit.name == line.name && habit.days == line.days && habit.minute == line.minute
                            2 -> sameName(habit.name, line.name) && habit.minute == line.minute
                            3 -> sameName(habit.name, line.name)
                            else -> sharesWord(habit.name, line.name)
                        }
                    }
                }
                if (found != null) {
                    matches[index] = found
                    used += found.id
                }
            }
        }

        val ids = habits.mapTo(mutableSetOf()) { it.id }
        val active = uniqueLines.mapIndexed { index, line ->
            val prior = matches[index]
            val since = when {
                prior == null || prior.days == line.days || prior.created >= today -> prior?.since
                else -> today
            }
            Habit(prior?.id ?: newId(ids), line.name, line.days, line.minute, prior?.created ?: today, null, since, line.why)
        }
        val ended = habits.mapNotNull { habit ->
            when {
                habit.ended != null -> habit
                habit.id in used || habit.created >= today -> null
                else -> habit.copy(ended = today)
            }
        }
        return active + ended
    }

    private fun parseTime(part: String): Int? {
        if (part == "noon") {
            return 720
        }
        if (part == "midnight") {
            return 0
        }
        val match = timePattern.matchEntire(part) ?: return null
        val (hours, minutes, half) = match.destructured
        if (minutes.isEmpty() && half.isEmpty()) {
            return null
        }
        val hour = hours.toInt()
        val minute = if (minutes.isEmpty()) 0 else minutes.toInt()
        if (minute > 59) {
            return null
        }
        if (half.isEmpty()) {
            return if (hour < 24) hour * 60 + minute else null
        }
        return if (hour in 1..12) (hour % 12 + if (half == "pm") 12 else 0) * 60 + minute else null
    }

    private fun parseDays(part: String): BooleanArray? {
        val result = BooleanArray(7)
        when (part) {
            "daily" -> return BooleanArray(7) { true }
            "weekdays" -> return BooleanArray(7) { it < 5 }
            "weekends" -> return BooleanArray(7) { it >= 5 }
        }
        if (part.contains('-')) {
            val sides = part.split('-')
            if (sides.size != 2) {
                return null
            }
            val start = dayIndex(sides[0]) ?: return null
            val end = dayIndex(sides[1]) ?: return null
            var index = start
            while (true) {
                result[index] = true
                if (index == end) {
                    break
                }
                index = (index + 1) % 7
            }
            return result
        }
        val day = dayIndex(part) ?: return null
        result[day] = true
        return result
    }

    private fun dayIndex(value: String): Int? = dayNames.indexOfFirst { value in it }.takeIf { it >= 0 }

    private fun formatDays(days: String): String {
        val enabled = days.map { it == '1' }
        val labels = listOf("mon", "tue", "wed", "thu", "fri", "sat", "sun")
        if (enabled.all { it }) {
            return ""
        }
        val selected = enabled.indices.filter { enabled[it] }
        if (selected.size >= 3 && selected.last() - selected.first() + 1 == selected.size) {
            return "${labels[selected.first()]}-${labels[selected.last()]}"
        }
        return selected.map { labels[it] }.joinToString(",")
    }

    /** Tabs, new lines and control characters become spaces, and runs of space become one. */
    internal fun collapse(value: String): String =
        value.map { if (it.isWhitespace() || it.isISOControl()) ' ' else it }.joinToString("")
            .split(' ').filter { it.isNotEmpty() }.joinToString(" ")

    private fun sameName(first: String, second: String): Boolean =
        first.lowercase(Locale.ROOT) == second.lowercase(Locale.ROOT)

    private fun sharesWord(first: String, second: String): Boolean {
        val words = Regex("[^\\p{L}\\p{N}]+").split(first.lowercase(Locale.ROOT))
            .filter { it.length >= 3 }.toSet()
        return Regex("[^\\p{L}\\p{N}]+").split(second.lowercase(Locale.ROOT))
            .any { it.length >= 3 && it in words }
    }

    private fun newId(used: MutableSet<String>): String {
        while (true) {
            val id = "%08x".format(Locale.ROOT, random.nextInt())
            if (used.add(id)) {
                return id
            }
        }
    }

    private val random = SecureRandom()
}

data class Settings(
    val first: Boolean = true,
    val every: Boolean = false,
    val times: List<Int> = listOf(1260),
    val dayStart: Int = 240,
    /** A reminder at each habit's own time. */
    val remind: Boolean = true,
    /** The list kept in sight, outside the app. */
    val pin: Boolean = true,
    val nudge: Boolean = true,
)

object Takeover {
    fun isDue(settings: Settings, now: Moment, closed: Moment?, woke: Long?, open: Int): Boolean {
        if (open == 0) {
            return false
        }
        val validClosed = closed?.takeIf { it.epoch <= now.epoch + 60 }
        val validWoke = woke?.takeIf { it <= now.epoch + 60 }
        val last = when {
            validClosed == null -> null
            validClosed.day < now.day -> null
            validClosed.day > now.day -> now.dayMinute
            else -> validClosed.dayMinute
        }
        if (settings.first && last == null) {
            return true
        }
        if (settings.times.any { time ->
                val timeMinute = Day.dayMinute(time, settings.dayStart)
                timeMinute <= now.dayMinute && (last == null || last < timeMinute)
            }) {
            return true
        }
        return settings.every && validWoke != null &&
            (validClosed == null || validClosed.epoch < validWoke)
    }

    fun minutesToNext(settings: Settings, nowDayMinute: Int): Int {
        val nextTime = settings.times.map { Day.dayMinute(it, settings.dayStart) }
            .filter { it > nowDayMinute }.minOrNull() ?: 1440
        return minOf(nextTime - nowDayMinute, 1440 - nowDayMinute)
    }
}

/** One habit coming up at its own time. [date] is a day after [day] when it comes after midnight. */
data class Reminder(val day: String, val date: String, val minute: Int, val habit: Habit) {
    companion object {
        /**
         * What to be reminded of next, soonest first. Only the files and the clock go in, so it can be
         * planned again after any change (D30).
         */
        fun next(
            habits: List<Habit>,
            settings: Settings,
            now: Moment,
            limit: Int,
            isDone: (id: String, day: String) -> Boolean,
        ): List<Reminder> {
            if (!settings.remind) {
                return emptyList()
            }
            val timed = Habit.ordered(habits, settings.dayStart).filter { it.minute != null }
            val next = mutableListOf<Reminder>()
            for (offset in 0 until 14) {
                val day = Day.adding(offset, now.day)
                for (habit in timed) {
                    val minute = habit.minute ?: continue
                    val isPast = offset == 0 && Day.dayMinute(minute, settings.dayStart) <= now.dayMinute
                    if (isPast || !habit.applies(day) || isDone(habit.id, day)) {
                        continue
                    }
                    if (next.size >= limit) {
                        return next
                    }
                    val date = if (minute < settings.dayStart) Day.adding(1, day) else day
                    next += Reminder(day, date, minute, habit)
                }
            }
            return next
        }
    }
}

data class Item(val habit: Habit, val done: Boolean)

/** Plain text files in one folder. Memory changes only after the file has. */
class Store(private val folder: File) {
    private class Tick(val done: Boolean, val epoch: Long)

    /** Month to day and habit to the tick that counts. */
    private val months = mutableMapOf<String, MutableMap<String, Tick>>()
    private var unknownSettings = emptyMap<String, String>()

    var habits: List<Habit>
        private set
    var goal: String?
        private set
    var settings: Settings = readSettings()
        private set

    /** When the takeover was last closed. */
    var closed: Long? = null
        private set

    /** When the device was last started, woken or unlocked. */
    var woke: Long? = null
        private set

    init {
        val list = HabitFile.read(records(HABITS).joinToString("\n") { it.joinToString("\t") })
        habits = list.habits
        goal = list.goal
        for (fields in records(STATE).filter { it.size == 2 }) {
            when (fields[0]) {
                "closed" -> closed = fields[1].toLongOrNull() ?: closed
                "woke" -> woke = fields[1].toLongOrNull() ?: woke
            }
        }
    }

    /** The running habits as text, ready to edit. */
    val text: String
        get() = ListText.write(habits, goal)

    fun save(text: String, today: String) {
        val list = ListText.readList(text)
        val updated = ListText.apply(list, habits, today)
        write(HABITS, HabitFile(updated, list.goal).text)
        habits = updated
        goal = list.goal
    }

    fun save(settings: Settings) {
        val tidy = settings.copy(times = settings.times.distinct().sorted())
        val values = linkedMapOf(
            "first" to if (tidy.first) "1" else "0",
            "every" to if (tidy.every) "1" else "0",
            "times" to tidy.times.joinToString(","),
            "dayStart" to tidy.dayStart.toString(),
            "remind" to if (tidy.remind) "1" else "0",
            "pin" to if (tidy.pin) "1" else "0",
            "nudge" to if (tidy.nudge) "1" else "0",
        ) + unknownSettings
        write(SETTINGS, values.entries.joinToString("") { "${it.key}\t${it.value}\n" })
        this.settings = tidy
    }

    /**
     * The list of [day]. Give [today] when [day] may be an earlier one (D35), and [keep] the rows already
     * on screen for it.
     */
    fun items(day: String, today: String = day, keep: Set<String> = emptySet()): List<Item> {
        val ticks = month(day)
        val done = { id: String -> ticks["$day\t$id"]?.done ?: false }
        return Habit.listed(habits, day, today, settings.dayStart, keep, done).map { Item(it, done(it.id)) }
    }

    fun isDone(id: String, day: String): Boolean = month(day)["$day\t$id"]?.done ?: false

    fun marks(habit: Habit, today: String, count: Int, until: String = today): String =
        habit.marks(today, count, until) { day -> isDone(habit.id, day) }

    fun record(today: String, count: Int = 35): List<RecordRow> = Habit.record(habits, today, count, ::isDone)

    fun tick(id: String, day: String, done: Boolean, epoch: Long) {
        val ticks = month(day)
        val key = "$day\t$id"
        // Never older than the tick it replaces, or a clock set back would make this one lose.
        val at = maxOf(epoch, ticks[key]?.epoch ?: epoch)
        append(ticksName(day), "$key\t${if (done) 1 else 0}\t$at\n")
        ticks[key] = Tick(done, at)
    }

    fun close(epoch: Long) {
        writeState(epoch, woke)
        closed = epoch
    }

    /** Keeps the latest start, wake or unlock. One from the future came from a wrong clock, so it gives way. */
    fun wake(epoch: Long, now: Long = epoch) {
        val known = woke
        if (known != null && known >= epoch && known <= now + 60) {
            return
        }
        writeState(closed, epoch)
        woke = epoch
    }

    fun isDue(now: Instant, zone: ZoneId): Boolean {
        val moment = Moment.at(now, zone, settings.dayStart)
        val last = closed?.let { Moment.at(Instant.ofEpochSecond(it), zone, settings.dayStart) }
        return Takeover.isDue(settings, moment, last, woke, items(moment.day).count { !it.done })
    }

    fun reminders(now: Moment, limit: Int): List<Reminder> = Reminder.next(habits, settings, now, limit, ::isDone)

    fun leftOpen(today: String): List<Habit> = Habit.leftOpen(habits, today, settings.dayStart, settings.nudge, ::isDone)

    // Reading

    /** The highest epoch wins. On a tie, the later line. */
    private fun month(day: String): MutableMap<String, Tick> = months.getOrPut(day.take(7)) {
        val ticks = mutableMapOf<String, Tick>()
        for (fields in records(ticksName(day))) {
            val epoch = fields.getOrNull(3)?.toLongOrNull()
            if (fields.size != 4 || epoch == null || (fields[2] != "0" && fields[2] != "1")) {
                continue
            }
            val key = "${fields[0]}\t${fields[1]}"
            if (epoch >= (ticks[key]?.epoch ?: Long.MIN_VALUE)) {
                ticks[key] = Tick(fields[2] == "1", epoch)
            }
        }
        ticks
    }

    private fun readSettings(): Settings {
        val values = records(SETTINGS).filter { it.size >= 2 }.associate { it[0] to it.drop(1).joinToString("\t") }
        unknownSettings = values - setOf("first", "every", "times", "dayStart", "remind", "pin", "nudge")
        val usual = Settings()
        return Settings(
            first = flag(values["first"]) ?: usual.first,
            every = flag(values["every"]) ?: usual.every,
            times = values["times"]?.let(::readTimes) ?: usual.times,
            dayStart = values["dayStart"]?.toIntOrNull()?.takeIf { it in 0..1439 } ?: usual.dayStart,
            remind = flag(values["remind"]) ?: usual.remind,
            pin = flag(values["pin"]) ?: usual.pin,
            nudge = flag(values["nudge"]) ?: usual.nudge,
        )
    }

    private fun readTimes(value: String): List<Int>? {
        if (value.isEmpty()) {
            return emptyList()
        }
        val times = value.split(',').map { it.toIntOrNull() ?: return null }
        return times.distinct().sorted().takeIf { all -> all.all { it in 0..1439 } }
    }

    private fun flag(value: String?): Boolean? = when (value) {
        "1" -> true
        "0" -> false
        else -> null
    }

    /** A missing file is an empty one. A file that is there but can't be read throws. */
    private fun records(name: String): List<List<String>> {
        val file = File(folder, name)
        if (!file.exists()) {
            return emptyList()
        }
        return file.readText().split('\n').filter { it.isNotEmpty() }.map { it.split('\t') }
    }

    // Writing

    private fun writeState(closed: Long?, woke: Long?) {
        write(STATE, (closed?.let { "closed\t$it\n" } ?: "") + (woke?.let { "woke\t$it\n" } ?: ""))
    }

    /** All of it or none of it. Never over a file that can't be read. */
    private fun write(name: String, body: String) {
        makeFolder()
        val target = File(folder, name)
        if (target.exists()) {
            target.inputStream().close()
        }
        val temp = File(folder, "$name.new")
        FileOutputStream(temp).use { output ->
            output.write(body.toByteArray())
            output.fd.sync()
        }
        Files.move(temp.toPath(), target.toPath(), StandardCopyOption.ATOMIC_MOVE)
    }

    private fun append(name: String, line: String) {
        makeFolder()
        RandomAccessFile(File(folder, name), "rw").use { file ->
            var torn = false
            if (file.length() > 0) {
                file.seek(file.length() - 1)
                torn = file.read() != '\n'.code
            }
            file.seek(file.length())
            // A torn last line can then only lose itself.
            file.write((if (torn) "\n$line" else line).toByteArray())
        }
    }

    private fun makeFolder() {
        if (!folder.isDirectory && !folder.mkdirs()) {
            throw IOException("Can't make ${folder.name}")
        }
    }

    private fun ticksName(day: String): String = "ticks-${day.take(7)}.tsv"

    companion object {
        fun hasList(folder: File): Boolean = File(folder, HABITS).exists()

        private const val HABITS = "habits.tsv"
        private const val SETTINGS = "settings.tsv"
        private const val STATE = "state.tsv"
    }
}
