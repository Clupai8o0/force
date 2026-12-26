/// The habit list as plain text, one habit a line: `Gym @ mon-fri 18:30`.
public enum ListText
{
    public struct Line: Hashable, Sendable
    {
        public var name: String
        public var days: String
        public var minute: Int?
        public var why: String?

        public init(name: String, days: String, minute: Int?, why: String? = nil)
        {
            self.name = name
            self.days = days
            self.minute = minute
            self.why = why
        }
    }

    public struct Document: Sendable
    {
        public var goal: String?
        public var lines: [Line]
    }

    // MARK: Reading

    /// Nil when there is no name on the line.
    public static func read(_ line: String) -> Line?
    {
        var text = Substring(tidy(line))
        guard !isWord(text) else {
            return nil
        }
        for bullet in bullets where drop(bullet, from: &text) {
            break
        }
        for box in boxes where drop(box, from: &text) {
            break
        }
        if let (name, days, minute) = split(text) {
            return Line(name: name, days: days, minute: minute)
        }
        return text.isEmpty ? nil : Line(name: String(text), days: everyDay, minute: nil)
    }

    /// Looks at scalars, not characters: an accent typed after the sign would join it into one character.
    private static func isWord(_ text: Substring) -> Bool
    {
        let start = text.unicodeScalars.prefix(2)
        return start.first == ">" || start.elementsEqual(["#"]) || start.elementsEqual(["#", " "])
    }

    /// Recognise the goal and whys before dropping a habit's leading mark.
    public static func readList(_ text: String) -> Document
    {
        var lines: [Line] = []
        var goals: [String] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let text = Substring(tidy(raw))
            if isWord(text) {
                let words = tidy(Substring(text.unicodeScalars.dropFirst()))
                guard !words.isEmpty else {
                    continue
                }
                if text.unicodeScalars.first == ">", let index = lines.indices.last {
                    lines[index].why = [lines[index].why, words].compactMap { $0 }.joined(separator: " ")
                } else {
                    goals.append(words)
                }
            } else if let line = read(String(text)) {
                lines.append(line)
            }
        }
        return Document(goal: goals.isEmpty ? nil : goals.joined(separator: " "), lines: lines)
    }

    private static let bullets = ["-", "*", "•"]
    private static let boxes = ["[ ]", "[x]", "[X]"]

    /// The name and the schedule either side of the last `@`. Nil when that is not what the text is.
    private static func split(_ text: Substring) -> (name: String, days: String, minute: Int?)?
    {
        guard let at = text.lastIndex(of: "@") else {
            return nil
        }
        let name = tidy(text[..<at])
        guard !name.isEmpty, let (days, minute) = schedule(text[text.index(after: at)...]) else {
            return nil
        }
        return (name, days, minute)
    }

    /// Drops one leading mark and the space after it.
    private static func drop(_ mark: String, from text: inout Substring) -> Bool
    {
        guard text == mark || text.hasPrefix(mark + " ") else {
            return false
        }
        text = text.dropFirst(mark.count + 1)
        return true
    }

    private static let everyDay = "1111111"
    private static let names = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
    private static let aliases = ["mon": 0, "tue": 1, "tues": 1, "wed": 2, "weds": 2,
                                  "thu": 3, "thur": 3, "thurs": 3, "fri": 4, "sat": 5, "sun": 6]

    /// Nil unless every part is understood.
    private static func schedule(_ text: Substring) -> (days: String, minute: Int?)?
    {
        let parts = text.lowercased().split { $0 == " " || $0 == "," }
        var minute: Int?
        var days = Set<Int>()
        var index = 0
        while index < parts.count {
            let part = parts[index]
            if part == "am" || part == "pm" {
                return nil
            }
            if index + 1 < parts.count, parts[index + 1] == "am" || parts[index + 1] == "pm" {
                guard let value = time(part + parts[index + 1]), minute == nil else {
                    return nil
                }
                minute = value
                index += 2
                continue
            }
            if let time = time(part) {
                guard minute == nil else {
                    return nil
                }
                minute = time
            } else if let more = weekdays(part) {
                days.formUnion(more)
            } else {
                return nil
            }
            index += 1
        }
        guard !parts.isEmpty else {
            return nil
        }
        let flags = days.isEmpty ? everyDay : String((0 ..< 7).map { days.contains($0) ? "1" : "0" })
        return (flags, minute)
    }

    private static func time(_ text: Substring) -> Int?
    {
        if text == "noon" { return 720 }
        if text == "midnight" { return 0 }
        var digits = text
        var half: Int?
        if digits.hasSuffix("am") || digits.hasSuffix("pm") {
            half = digits.hasSuffix("pm") ? 12 : 0
            digits = digits.dropLast(2)
        }
        let parts = digits.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 || (parts.count == 1 && half != nil), (1 ... 2).contains(parts[0].count),
              let hour = number(parts[0]) else {
            return nil
        }
        var minute = 0
        if parts.count == 2 {
            guard parts[1].count == 2, let value = number(parts[1]), value < 60 else {
                return nil
            }
            minute = value
        }
        if let half {
            return (1 ... 12).contains(hour) ? (hour % 12 + half) * 60 + minute : nil
        }
        return hour < 24 ? hour * 60 + minute : nil
    }

    private static func number(_ text: Substring) -> Int?
    {
        text.utf8.allSatisfy { (UInt8(ascii: "0") ... UInt8(ascii: "9")).contains($0) } ? Int(text) : nil
    }

    private static func weekdays(_ text: Substring) -> [Int]?
    {
        switch text {
        case "daily": return Array(0 ..< 7)
        case "weekdays": return Array(0 ..< 5)
        case "weekends": return [5, 6]
        default: break
        }
        let ends = text.split(separator: "-", omittingEmptySubsequences: false).map { end in
            aliases[String(end)] ?? names.firstIndex { $0 == end }
        }
        switch (ends.count, ends.first ?? nil, ends.last ?? nil) {
        case let (1, day?, _):
            return [day]
        case let (2, from?, to?):
            return (0 ... (to - from + 7) % 7).map { (from + $0) % 7 }
        default:
            return nil
        }
    }

    // MARK: Writing

    public static func write(_ line: Line) -> String
    {
        let name = tidy(line.name)
        let on = (0 ..< 7).filter { Array(line.days.utf8)[$0] == UInt8(ascii: "1") }
        var parts: [String] = []
        if on.count >= 3, on.count < 7, on.last! - on.first! == on.count - 1 {
            parts.append("\(names[on.first!].prefix(3))-\(names[on.last!].prefix(3))")
        } else if on.count < 7 {
            parts.append(on.map { String(names[$0].prefix(3)) }.joined(separator: ","))
        }
        if let minute = line.minute {
            parts.append(clock(minute))
        }
        // A name that would read as a name and a schedule gets a schedule of its own.
        if parts.isEmpty, split(Substring(name)) != nil {
            parts.append("daily")
        }
        let text = parts.isEmpty ? name : "\(name) @ \(parts.joined(separator: " "))"
        // Reading drops one mark, then one box, so a box in front keeps a name that starts with either.
        let isMarked = (bullets + boxes).contains { name == $0 || name.hasPrefix($0 + " ") }
            || isWord(Substring(name))
        let habit = isMarked ? "[ ] \(text)" : text
        return habit + (line.why.map { "\n> \(tidy($0))" } ?? "")
    }

    public static func write(habits: [Habit], goal: String?) -> String
    {
        let lines = habits.filter { $0.ended == nil }.map {
            write(Line(name: $0.name, days: $0.days, minute: $0.minute, why: $0.why))
        }
        return ((goal.map { ["# \(tidy($0))"] } ?? []) + lines).joined(separator: "\n")
    }

    /// `07:00`
    public static func clock(_ minute: Int) -> String
    {
        "\(Day.padded(minute / 60, 2)):\(Day.padded(minute % 60, 2))"
    }

    /// Tabs, new lines and control characters become spaces, and runs of space become one.
    static func tidy(_ text: some StringProtocol) -> String
    {
        // By scalar: a space and an accent after it are one character, and dropping that would lose the accent.
        text.unicodeScalars.split { $0.properties.isWhitespace || $0.properties.generalCategory == .control }
            .map { String(String.UnicodeScalarView($0)) }.joined(separator: " ")
    }

    // MARK: Saving an edit

    /// Matches the lines to the habits that are still running, so the history stays with a habit whose
    /// name, days or time changed.
    public static func apply(_ text: String, to habits: [Habit], today: String) -> [Habit]
    {
        apply(readList(text), to: habits, today: today)
    }

    public static func apply(_ list: Document, to habits: [Habit], today: String) -> [Habit]
    {
        var seen = Set<Line>()
        let lines = list.lines.filter {
            seen.insert(Line(name: $0.name, days: $0.days, minute: $0.minute)).inserted
        }
        var left = habits.filter { $0.ended == nil }
        var matches = [Habit?](repeating: nil, count: lines.count)

        let passes: [(Line, Habit) -> Bool] = [
            { $0.name == $1.name && $0.days == $1.days && $0.minute == $1.minute },
            { $0.name.lowercased() == $1.name.lowercased() && $0.minute == $1.minute },
            { $0.name.lowercased() == $1.name.lowercased() },
            { !words($0.name).isDisjoint(with: words($1.name)) },
        ]
        for isSame in passes {
            for index in lines.indices where matches[index] == nil {
                if let found = left.firstIndex(where: { isSame(lines[index], $0) }) {
                    matches[index] = left.remove(at: found)
                }
            }
        }

        var used = Set(habits.map(\.id))
        var next = lines.indices.map { index in
            let line = lines[index]
            var habit = matches[index]
                ?? Habit(id: newId(&used), name: "", days: "", minute: nil, created: today, ended: nil)
            habit.name = line.name
            if habit.days != line.days, habit.created < today {
                habit.since = today
            }
            habit.days = line.days
            habit.minute = line.minute
            habit.why = line.why
            return habit
        }
        let dropped = Set(left.map(\.id))
        for var habit in habits where habit.ended != nil || dropped.contains(habit.id) {
            if habit.ended == nil {
                guard habit.created < today else {
                    continue
                }
                habit.ended = today
            }
            next.append(habit)
        }
        return next
    }

    private static func words(_ name: String) -> Set<Substring>
    {
        Set(name.lowercased().split { !$0.isLetter && !$0.isNumber }.filter { $0.count >= 3 }
            .map { Substring(String($0)) })
    }

    private static func newId(_ used: inout Set<String>) -> String
    {
        while true {
            let id = String(UInt32.random(in: .min ... .max), radix: 16)
            let padded = String(repeating: "0", count: 8 - id.count) + id
            if used.insert(padded).inserted {
                return padded
            }
        }
    }
}
