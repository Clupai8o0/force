public struct RecordRow: Equatable, Sendable, Encodable
{
    public let id: String, name: String, marks: String
    public let since: String?, ended: String?
}

public struct Habit: Identifiable, Equatable, Sendable
{
    public let id: String
    public var name: String
    /// Seven `0` or `1`, Monday first.
    public var days: String
    /// Minutes after midnight, or nil for any time.
    public var minute: Int?
    public let created: String
    /// The first day it no longer applies.
    public var ended: String?
    /// The day its days were last changed.
    public var since: String?
    public var why: String?

    public init(id: String, name: String, days: String, minute: Int?, created: String, ended: String?, since: String? = nil, why: String? = nil)
    {
        self.id = id
        self.name = name
        self.days = days
        self.minute = minute
        self.created = created
        self.ended = ended
        self.since = since
        self.why = why
    }

    public func applies(on day: String) -> Bool
    {
        guard created <= day, ended.map({ day < $0 }) ?? true, let weekday = Day.weekday(day) else {
            return false
        }
        return Array(days.utf8)[weekday] == UInt8(ascii: "1")
    }

    public func counts(on day: String, today: String, ticked: Bool) -> Bool
    {
        if since.map({ day >= $0 }) ?? true || day >= today {
            return applies(on: day)
        }
        return created <= day && (ended.map({ day < $0 }) ?? true) && ticked
    }

    /// `count` days ending on `until`, the day shown, as they look from `today`.
    public func marks(
        today: String,
        count: Int,
        until: String? = nil,
        isDone: (_ day: String) throws -> Bool
    ) rethrows -> String
    {
        guard count > 0 else { return "" }
        return try (0 ..< count).map { offset in
            let day = Day.adding(offset - count + 1, to: until ?? today)
            let ticked = try isDone(day)
            return counts(on: day, today: today, ticked: ticked) ? (ticked ? "x" : "o") : "-"
        }.joined()
    }

    /// Habits with a time first, by when they fall in the day, then the rest. File order breaks ties.
    public static func ordered(_ habits: [Habit], dayStart: Int) -> [Habit]
    {
        let keyed = habits.enumerated().map { index, habit in
            (habit.minute.map { Day.dayMinute(clock: $0, dayStart: dayStart) } ?? 1440, index, habit)
        }
        return keyed.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
    }

    /// The list of `day` as it looks from `today`: an earlier day holds what counted on it (D35).
    /// `keep` is the rows a screen already shows for that day. They stay as if ticked, so a tick
    /// taken off by mistake can be put back.
    public static func listed(
        _ habits: [Habit],
        on day: String,
        today: String,
        dayStart: Int,
        keep: Set<String> = [],
        isDone: (_ id: String) throws -> Bool
    ) rethrows -> [Habit]
    {
        try ordered(
            habits.filter { try $0.counts(on: day, today: today, ticked: keep.contains($0.id) || isDone($0.id)) },
            dayStart: dayStart
        )
    }

    public static func leftOpen(
        _ habits: [Habit],
        today: String,
        dayStart: Int,
        nudge: Bool = true,
        isDone: (_ id: String, _ day: String) throws -> Bool
    ) rethrows -> [Habit]
    {
        guard nudge else { return [] }
        var left: [Habit] = []
        for habit in habits where habit.applies(on: today) {
            if try isDone(habit.id, today) {
                continue
            }
            for offset in 1 ... 7 {
                let day = Day.adding(-offset, to: today)
                let ticked = try isDone(habit.id, day)
                if habit.counts(on: day, today: today, ticked: ticked) {
                    if !ticked {
                        left.append(habit)
                    }
                    break
                }
            }
        }
        return ordered(left, dayStart: dayStart)
    }

    public static func record(
        _ habits: [Habit], today: String, count: Int,
        isDone: (_ id: String, _ day: String) throws -> Bool
    ) rethrows -> [RecordRow]
    {
        try habits.compactMap { habit in
            let marks = try habit.marks(today: today, count: count) { day in
                try isDone(habit.id, day)
            }
            if let ended = habit.ended, ended <= today, marks.allSatisfy({ $0 == "-" }) {
                return nil
            }
            return RecordRow(id: habit.id, name: habit.name, marks: marks, since: habit.since, ended: habit.ended)
        }
    }

    // MARK: File line

    init?(line: Substring)
    {
        let parts = line.split(separator: "\t", maxSplits: 6, omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 6, !parts[0].isEmpty,
              parts[1].utf8.count == 7, parts[1].allSatisfy({ $0 == "0" || $0 == "1" }),
              Day.number(parts[3]) != nil, parts[4] == "-" || Day.number(parts[4]) != nil else {
            return nil
        }
        let hasSince = parts.count == 7 && (parts[5] == "-" || Day.number(parts[5]) != nil)
        let habitName = hasSince ? parts[6] : parts[5...].joined(separator: "\t")
        guard !habitName.isEmpty else { return nil }
        if parts[2] == "-" {
            minute = nil
        } else if let value = Int(parts[2]), (0 ..< 1440).contains(value) {
            minute = value
        } else {
            return nil
        }
        id = parts[0]
        days = parts[1]
        created = parts[3]
        ended = parts[4] == "-" ? nil : parts[4]
        since = hasSince && parts[5] != "-" ? parts[5] : nil
        name = habitName
        why = nil
    }

    var line: String {
        [id, days, minute.map(String.init) ?? "-", created, ended ?? "-", since ?? "-", ListText.tidy(name)]
            .joined(separator: "\t") + "\n"
    }
}

/// The goal and whys share the habits' one atomic file write.
struct HabitFile
{
    let habits: [Habit]
    let goal: String?

    init(habits: [Habit], goal: String?)
    {
        self.habits = habits
        self.goal = goal
    }

    init(reading text: String)
    {
        var habits: [Habit] = []
        var goal: String?
        var whys: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            if parts.first == "goal" {
                let text = parts.dropFirst().joined(separator: "\t")
                if !text.isEmpty {
                    goal = text
                }
            } else if parts.first == "why" {
                if parts.count == 3, !parts[2].isEmpty {
                    whys[String(parts[1])] = String(parts[2])
                }
            } else if let habit = Habit(line: line) {
                habits.append(habit)
            }
        }
        self.habits = habits.map { habit in
            var habit = habit
            habit.why = whys[habit.id]
            return habit
        }
        self.goal = goal
    }

    var text: String {
        (goal.map { "goal\t\(ListText.tidy($0))\n" } ?? "") + habits.map { habit in
            habit.line + (habit.why.map { "why\t\(habit.id)\t\(ListText.tidy($0))\n" } ?? "")
        }.joined()
    }
}
