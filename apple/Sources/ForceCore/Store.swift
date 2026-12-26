import Foundation

public struct Item: Identifiable, Equatable, Sendable
{
    public let habit: Habit
    public var done: Bool

    public var id: String {
        habit.id
    }
}

/// Plain text files in one folder. Memory changes only after the file has.
public final class Store
{
    public private(set) var habits: [Habit]
    public private(set) var goal: String?
    public private(set) var settings: Settings
    /// When the takeover was last closed.
    public private(set) var closed: Int?
    /// When the device was last started, woken or unlocked.
    public private(set) var woke: Int?

    private let folder: URL
    /// Month to day and habit to the tick that counts.
    private var months: [String: [String: Tick]] = [:]

    private struct Tick
    {
        let done: Bool
        let epoch: Int
    }

    /// A missing file is an empty one. A file that is there but can't be read throws.
    public init(folder: URL) throws
    {
        self.folder = folder
        let list = try HabitFile(reading: Self.read(folder, "habits.tsv"))
        habits = list.habits
        goal = list.goal
        settings = try Settings(reading: Self.read(folder, "settings.tsv"))
        for line in try Self.read(folder, "state.tsv").split(separator: "\n") {
            let parts = line.split(separator: "\t")
            guard parts.count == 2, let epoch = Int(parts[1]) else {
                continue
            }
            switch parts[0] {
            case "closed": closed = epoch
            case "woke": woke = epoch
            default: break
            }
        }
    }

    // MARK: The list

    /// The running habits as text, ready to edit.
    public var text: String {
        ListText.write(habits: habits, goal: goal)
    }

    public func save(text: String, today: String) throws
    {
        let list = ListText.readList(text)
        let next = ListText.apply(list, to: habits, today: today)
        try write("habits.tsv", HabitFile(habits: next, goal: list.goal).text)
        habits = next
        goal = list.goal
    }

    public func save(_ settings: Settings) throws
    {
        try write("settings.tsv", settings.text)
        self.settings = settings
    }

    // MARK: Days

    /// The list of `day`. Give `today` when `day` may be an earlier one (D35), and `keep` the rows
    /// already on screen for it.
    public func items(on day: String, today: String? = nil, keep: Set<String> = []) throws -> [Item]
    {
        let ticks = try month(of: day)
        let done = { (id: String) in ticks[Self.key(day, id)]?.done ?? false }
        return Habit.listed(habits, on: day, today: today ?? day, dayStart: settings.dayStart, keep: keep, isDone: done)
            .map { Item(habit: $0, done: done($0.id)) }
    }

    public func isDone(_ id: String, on day: String) throws -> Bool
    {
        try month(of: day)[Self.key(day, id)]?.done ?? false
    }

    public func marks(for habit: Habit, today: String, count: Int, until: String? = nil) throws -> String
    {
        try habit.marks(today: today, count: count, until: until) { day in
            try isDone(habit.id, on: day)
        }
    }

    public func record(today: String, count: Int = 35) throws -> [RecordRow]
    {
        try Habit.record(habits, today: today, count: count) { id, day in
            try isDone(id, on: day)
        }
    }

    /// Where the list is on an iPhone: the folder `Force` in the group Force's apps are in.
    /// One place, because an app that looks anywhere else finds no list. Nil outside the group.
    public static func shared() -> URL?
    {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.clupai.force")?
            .appending(path: "Force", directoryHint: .isDirectory)
    }

    public static func hasList(in folder: URL) -> Bool
    {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent("habits.tsv").path)
    }

    public func tick(_ id: String, on day: String, done: Bool, at epoch: Int) throws
    {
        let ticks = try month(of: day)
        // Never older than the tick it replaces, or a clock set back would make this one lose.
        let epoch = max(epoch, ticks[Self.key(day, id)]?.epoch ?? epoch)
        try append("ticks-\(day.prefix(7)).tsv", "\(day)\t\(id)\t\(done ? 1 : 0)\t\(epoch)\n")
        months[String(day.prefix(7))]?[Self.key(day, id)] = Tick(done: done, epoch: epoch)
    }

    private static func key(_ day: String, _ id: String) -> String
    {
        "\(day)\t\(id)"
    }

    private func month(of day: String) throws -> [String: Tick]
    {
        let month = String(day.prefix(7))
        if let loaded = months[month] {
            return loaded
        }
        let ticks = try Self.ticks(in: Self.read(folder, "ticks-\(month).tsv"))
        months[month] = ticks
        return ticks
    }

    /// The highest epoch wins. On a tie, the later line.
    private static func ticks(in text: String) -> [String: Tick]
    {
        var ticks: [String: Tick] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard parts.count == 4, Day.number(String(parts[0])) != nil, !parts[1].isEmpty,
                  parts[2] == "0" || parts[2] == "1", let epoch = Int(parts[3]) else {
                continue
            }
            let key = "\(parts[0])\t\(parts[1])"
            if ticks[key].map({ $0.epoch <= epoch }) ?? true {
                ticks[key] = Tick(done: parts[2] == "1", epoch: epoch)
            }
        }
        return ticks
    }

    // MARK: The takeover

    public func isDue(now date: Date, timeZone: TimeZone) throws -> Bool
    {
        let now = Moment(date, timeZone: timeZone, dayStart: settings.dayStart)
        let closed = closed.map {
            Moment(Date(timeIntervalSince1970: TimeInterval($0)), timeZone: timeZone, dayStart: settings.dayStart)
        }
        let open = try items(on: now.day).count { !$0.done }
        return Takeover.isDue(settings, now: now, closed: closed, woke: woke, open: open)
    }

    public func reminders(now: Moment, limit: Int) throws -> [Reminder]
    {
        try Reminder.next(habits, settings: settings, now: now, limit: limit, isDone: isDone)
    }

    public func leftOpen(on today: String) throws -> [Habit]
    {
        try Habit.leftOpen(habits, today: today, dayStart: settings.dayStart, nudge: settings.nudge) { id, day in
            try isDone(id, on: day)
        }
    }

    public func close(at epoch: Int) throws
    {
        try write("state.tsv", Self.state(closed: epoch, woke: woke))
        closed = epoch
    }

    /// Keeps the latest start, wake or unlock. One from the future came from a wrong clock, so it gives way.
    public func wake(at epoch: Int) throws
    {
        if let woke, woke >= epoch, woke <= epoch + 60 {
            return
        }
        try write("state.tsv", Self.state(closed: closed, woke: epoch))
        woke = epoch
    }

    private static func state(closed: Int?, woke: Int?) -> String
    {
        (closed.map { "closed\t\($0)\n" } ?? "") + (woke.map { "woke\t\($0)\n" } ?? "")
    }

    // MARK: Files

    private static func read(_ folder: URL, _ name: String) throws -> String
    {
        do {
            return try String(decoding: Data(contentsOf: folder.appending(path: name)), as: UTF8.self)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return ""
        }
    }

    /// All of it or none of it. Never over a file that can't be read.
    private func write(_ name: String, _ text: String) throws
    {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileHandle(forReadingFrom: url).close()
        }
        try Data(text.utf8).write(to: url, options: .atomic)
    }

    private func append(_ name: String, _ line: String) throws
    {
        let url = folder.appending(path: name)
        guard FileManager.default.fileExists(atPath: url.path) else {
            try write(name, line)
            return
        }
        let file = try FileHandle(forUpdating: url)
        defer {
            try? file.close()
        }
        let end = try file.seekToEnd()
        var data = Data(line.utf8)
        if end > 0 {
            try file.seek(toOffset: end - 1)
            // A torn last line can then only lose itself.
            if try file.read(upToCount: 1) != Data("\n".utf8) {
                data.insert(UInt8(ascii: "\n"), at: 0)
            }
        }
        try file.write(contentsOf: data)
    }
}
