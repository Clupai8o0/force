import Foundation

public struct Finding: Equatable, Sendable
{
    public let kind: String
    public let id: String, name: String
    public let days: [String]
    public let before: String?
    public let ticked: [String]
    public let key: String
}

public enum Findings: Sendable
{
    private static func habitDay(_ record: EngineRecord, _ habit: EngineHabit, _ index: Int) -> String
    {
        Days.back(record.today, habit.marks.utf16.count - 1 - index)
    }

    private static func takenOffList(_ record: EngineRecord, _ habit: EngineHabit) -> Bool
    {
        habit.ended.map { $0 <= record.today } ?? false
    }

    public static func all(_ record: EngineRecord) -> [Finding]
    {
        var three: [Finding] = [], two: [Finding] = [], weekdays: [Finding] = []
        for habit in record.habits {
            let marks = Array(habit.marks.utf16)
            if takenOffList(record, habit) || marks.last != 111 {
                continue
            }
            var index = marks.count - 2
            var runIndexes: [Int] = []
            while index >= 0 && marks[index] != 120 {
                if marks[index] == 111 {
                    runIndexes.append(index)
                }
                index -= 1
            }
            let run = runIndexes.count
            if run == 2 || run == 3 {
                let kind = run == 2 ? "two" : "three"
                let days = runIndexes.reversed().map { habitDay(record, habit, $0) }
                let before = index >= 0 && marks[index] == 120 ? habitDay(record, habit, index) : nil
                let finding = Finding(kind: kind, id: habit.id, name: habit.name, days: days, before: before,
                    ticked: [], key: "\(kind):\(habit.id):\(record.today)")
                if run == 2 {
                    two.append(finding)
                } else {
                    three.append(finding)
                }
                continue
            }
            if run >= 4 {
                continue
            }
            let positions = [7, 14, 21, 28].map { marks.count - 1 - $0 }
            if positions.contains(where: { $0 < 0 || $0 >= marks.count }) {
                continue
            }
            if positions.prefix(3).contains(where: { marks[$0] != 111 }) || marks[positions[3]] == 111 {
                continue
            }
            let recent = (1...7).map { marks.count - 1 - $0 }.filter { $0 >= 0 && marks[$0] == 120 }
            if recent.isEmpty {
                continue
            }
            weekdays.append(Finding(kind: "weekday", id: habit.id, name: habit.name,
                days: positions.prefix(3).reversed().map { habitDay(record, habit, $0) }, before: nil,
                ticked: recent.reversed().map { habitDay(record, habit, $0) }, key: "weekday:\(habit.id):\(record.today)"))
        }
        return three + two + weekdays
    }

    public static func pick(_ record: EngineRecord) -> Finding?
    {
        all(record).first
    }

    private static func namedYesterday(_ day: String, _ today: String) -> String
    {
        Days.long(day) + (day == Days.back(today, 1) ? " (yesterday)" : "")
    }

    public static func lineFacts(_ record: EngineRecord, _ finding: Finding) -> String
    {
        var lines = ["Today is \(Days.full(record.today)).", "Habit: \(finding.name)", "It is on today's list and not ticked yet."]
        if finding.kind == "weekday" {
            let dayName = Days.weekday(finding.days.first ?? record.today)
            lines.append("It was left open on the last 3 \(dayName)s: \(Days.join(finding.days.map(Days.short))).")
            lines.append("In the 7 days before today it was ticked on: \(Days.join(finding.ticked.map { namedYesterday($0, record.today) })).")
        } else {
            let count = finding.kind == "two" ? 2 : 3
            lines.append("It was left open on its last \(count) days on the list: \(Days.join(finding.days.map { namedYesterday($0, record.today) })).")
            if let before = finding.before {
                lines.append("Before that it was ticked on \(Days.long(before)).")
            }
        }
        return lines.joined(separator: "\n")
    }

    // Before its days were changed, only its ticks are known (D35).
    private static func reviewRows(_ record: EngineRecord, _ span: Int) -> (lines: [String], rows: [(name: String, line: String)])
    {
        let days = min(span, max(0, (record.habits.first?.marks.utf16.count ?? 1) - 1))
        let first = days > 0 ? Days.back(record.today, days) : nil
        let last = Days.back(record.today, 1)
        var lines = ["Today is \(Days.full(record.today))."]
        if days == 1 {
            lines.append("The day before today: \(Days.long(last)) (yesterday).")
        } else if days > 1, let first {
            lines.append("The \(days) days before today: \(Days.long(first)) to \(namedYesterday(last, record.today)).")
        }
        var rows: [(name: String, line: String)] = []
        for habit in record.habits {
            let end = habit.marks.utf16.count - 1
            let start = EngineText.subtract(end, days)
            let range = Array(EngineText.slice(habit.marks, start, end).utf16)
            var listed = 0
            var ticked: [String] = [], open: [String] = []
            for (offset, mark) in range.enumerated() {
                let day = Days.back(record.today, range.count - offset)
                if mark != 45 && (habit.since.map { day >= $0 } ?? true) && (habit.ended.map { day < $0 } ?? true) {
                    listed += 1
                    if mark == 120 {
                        ticked.append(day)
                    } else {
                        open.append(day)
                    }
                }
            }
            if listed == 0 {
                continue
            }
            var name = habit.name
            if let since = habit.since, let first, since > first {
                name += ", since its days were changed on \(namedYesterday(since, record.today))"
            }
            if takenOffList(record, habit), let ended = habit.ended {
                name += ended == record.today ? ", taken off the list today" : ", taken off the list on \(namedYesterday(ended, record.today))"
            }
            var line = "\(name): on the list \(listed) \(listed == 1 ? "day" : "days"), ticked \(ticked.count)"
            if !open.isEmpty {
                line += ", left open \(open.count): \(Days.join(open.map { namedYesterday($0, record.today) }))"
            }
            rows.append((habit.name, line + "."))
        }
        return (lines, rows)
    }

    public static func reviewFacts(_ record: EngineRecord, span: Int) -> String?
    {
        let (lines, rows) = reviewRows(record, span)
        return rows.isEmpty ? nil : (lines + rows.map(\.line)).joined(separator: "\n")
    }

    public static func reviewNames(_ record: EngineRecord, span: Int) -> [String]
    {
        reviewRows(record, span).rows.map(\.name)
    }

    private static func onToday(_ record: EngineRecord) -> [EngineHabit]
    {
        record.habits.filter { !takenOffList(record, $0) && $0.marks.utf16.last != 45 }
    }

    public static func talkFacts(_ record: EngineRecord) -> String
    {
        let review = reviewFacts(record, span: 28) ?? "Today is \(Days.full(record.today))."
        let today = onToday(record).map { "\($0.name) \($0.marks.utf16.last == 111 ? "open" : "ticked")" }
        return today.isEmpty ? review : review + "\nToday so far: " + today.joined(separator: ", ") + "."
    }

    public static func talkNames(_ record: EngineRecord) -> [String]
    {
        reviewNames(record, span: 28) + onToday(record).map(\.name)
    }
}
