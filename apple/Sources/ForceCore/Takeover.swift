/// When the list takes over the screen.
public struct Settings: Equatable, Sendable
{
    /// The models the engine asks (D42). The Mac keeps a name for each: the app itself asks no model.
    public enum ModelKey: String, CaseIterable, Sendable
    {
        case claude, gpt

        /// The model the engine asks when no name is kept. A test holds it to `engine/cli.js`.
        public var shown: String {
            switch self {
            case .claude: "claude-opus-5-6"
            case .gpt: "gpt-6.3-astra"
            }
        }
    }

    /// The first time the device is used each day.
    public var first = true
    /// Every start, wake or unlock.
    public var every = false
    /// Minutes after midnight, sorted, no repeats.
    public var times = [1260]
    /// Minutes after midnight when a new day starts.
    public var dayStart = 240
    /// A reminder at each habit's own time.
    public var remind = true
    /// The list kept in sight, outside the app.
    public var pin = true
    /// Whether to show the left-open line.
    public var nudge = true
    /// Lines a newer version wrote. Kept as they were.
    var unknown: [String] = []

    public init() {}

    public init(reading text: String)
    {
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else {
                continue
            }
            let value = parts[1]
            switch parts[0] {
            case "first": first = Self.flag(value) ?? first
            case "every": every = Self.flag(value) ?? every
            case "times": times = Self.times(value) ?? times
            case "dayStart": dayStart = Self.minute(value) ?? dayStart
            case "remind": remind = Self.flag(value) ?? remind
            case "pin": pin = Self.flag(value) ?? pin
            case "nudge": nudge = Self.flag(value) ?? nudge
            default: unknown.append(String(line))
            }
        }
    }

    var text: String {
        let known = [
            "first\t\(first ? 1 : 0)",
            "every\t\(every ? 1 : 0)",
            "times\t\(Set(times).sorted().map(String.init).joined(separator: ","))",
            "dayStart\t\(dayStart)",
            "remind\t\(remind ? 1 : 0)",
            "pin\t\(pin ? 1 : 0)",
            "nudge\t\(nudge ? 1 : 0)",
        ]
        return (known + unknown).map { $0 + "\n" }.joined()
    }

    /// What is kept of a typed name: letters, digits and `. _ : / -`, 64 at most.
    public static func modelName(_ text: String) -> String
    {
        let bytes = text.utf8.filter {
            switch $0 {
            case 65 ... 90, 97 ... 122, 48 ... 57, 46, 95, 58, 47, 45:
                return true
            default:
                return false
            }
        }
        return String(decoding: bytes.prefix(64), as: UTF8.self)
    }

    /// The name kept for a model, or nothing. The last line with the key counts.
    public func model(_ key: ModelKey) -> String
    {
        let prefix = key.rawValue + "\t"
        guard let line = unknown.last(where: { $0.hasPrefix(prefix) }) else {
            return ""
        }
        let value = String(line.dropFirst(prefix.count))
        return Self.modelName(value) == value ? value : ""
    }

    public mutating func setModel(_ key: ModelKey, _ text: String)
    {
        let prefix = key.rawValue + "\t"
        unknown.removeAll { $0.hasPrefix(prefix) }
        let name = Self.modelName(text)
        if !name.isEmpty {
            unknown.append(prefix + name)
        }
    }

    private static func flag(_ text: Substring) -> Bool?
    {
        text == "1" ? true : text == "0" ? false : nil
    }

    private static func minute(_ text: Substring) -> Int?
    {
        Int(text).flatMap { (0 ..< 1440).contains($0) ? $0 : nil }
    }

    private static func times(_ text: Substring) -> [Int]?
    {
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
        if text.isEmpty {
            return []
        }
        let minutes = parts.compactMap(minute)
        return minutes.count == parts.count ? Set(minutes).sorted() : nil
    }
}

public enum Takeover
{
    /// The whole rule. Facts from the files and the clock go in, and nothing else does: there is no
    /// "already shown" flag anywhere (D8).
    /// - Parameters:
    ///   - closed: when the takeover was last closed.
    ///   - woke: when the device was last started, woken or unlocked.
    ///   - open: how many of today's habits are not ticked.
    public static func isDue(_ settings: Settings, now: Moment, closed: Moment?, woke: Int?, open: Int) -> Bool
    {
        guard open > 0 else {
            return false
        }
        // More than a minute in the future is a clock that was wrong.
        let closed = closed.flatMap { $0.epoch > now.epoch + 60 ? nil : $0 }
        let woke = woke.flatMap { $0 > now.epoch + 60 ? nil : $0 }

        var last: Int?
        if let closed, closed.day >= now.day {
            last = closed.day == now.day ? closed.dayMinute : now.dayMinute
        }
        if settings.first, last == nil {
            return true
        }
        for time in settings.times {
            let time = Day.dayMinute(clock: time, dayStart: settings.dayStart)
            if time <= now.dayMinute, last.map({ $0 < time }) ?? true {
                return true
            }
        }
        if settings.every, let woke {
            return closed.map { $0.epoch < woke } ?? true
        }
        return false
    }

    /// When to look again: the next set time, or the end of the day.
    public static func minutesToNext(_ settings: Settings, now: Int) -> Int
    {
        let times = settings.times.map { Day.dayMinute(clock: $0, dayStart: settings.dayStart) }
        return (times.filter { $0 > now }.min() ?? 1440) - now
    }
}
