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

    public init(id: String, name: String, days: String, minute: Int?, created: String, ended: String?)
    {
        self.id = id
        self.name = name
        self.days = days
        self.minute = minute
        self.created = created
        self.ended = ended
    }

    public func applies(on day: String) -> Bool
    {
        guard created <= day, ended.map({ day < $0 }) ?? true, let weekday = Day.weekday(day) else {
            return false
        }
        return Array(days.utf8)[weekday] == UInt8(ascii: "1")
    }

    /// Habits with a time first, by when they fall in the day, then the rest. File order breaks ties.
    public static func ordered(_ habits: [Habit], dayStart: Int) -> [Habit]
    {
        let keyed = habits.enumerated().map { index, habit in
            (habit.minute.map { Day.dayMinute(clock: $0, dayStart: dayStart) } ?? 1440, index, habit)
        }
        return keyed.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
    }

    public static func leftOpen(
        _ habits: [Habit],
        today: String,
        dayStart: Int,
        isDone: (_ id: String, _ day: String) throws -> Bool
    ) rethrows -> [Habit]
    {
        var left: [Habit] = []
        for habit in habits where habit.applies(on: today) {
            if try isDone(habit.id, today) {
                continue
            }
            for offset in 1 ... 7 {
                let day = Day.adding(-offset, to: today)
                if habit.applies(on: day) {
                    if try isDone(habit.id, day) == false {
                        left.append(habit)
                    }
                    break
                }
            }
        }
        return ordered(left, dayStart: dayStart)
    }

    // MARK: File line

    init?(line: Substring)
    {
        let parts = line.split(separator: "\t", maxSplits: 5, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 6, !parts[0].isEmpty, !parts[5].isEmpty,
              parts[1].utf8.count == 7, parts[1].allSatisfy({ $0 == "0" || $0 == "1" }),
              Day.number(parts[3]) != nil, parts[4] == "-" || Day.number(parts[4]) != nil else {
            return nil
        }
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
        name = parts[5]
    }

    var line: String {
        [id, days, minute.map(String.init) ?? "-", created, ended ?? "-", ListText.tidy(name)]
            .joined(separator: "\t") + "\n"
    }
}
