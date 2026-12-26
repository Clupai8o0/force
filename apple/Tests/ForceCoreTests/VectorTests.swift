@testable import ForceCore
import Foundation
import Testing

/// Every case in `spec/vectors.json`, which the Android tests read too.
struct VectorTests
{
    private struct Vectors: Decodable
    {
        let moments: [MomentCase]
        let weekdays: [WeekdayCase]
        let lines: [LineCase]
        let edits: [EditCase]
        let applies: [AppliesCase]
        let order: [OrderCase]
        let ticks: [TickCase]
        let takeover: [TakeoverCase]
        let next: [NextCase]
        let settings: [SettingsCase]
        let reminders: [ReminderCase]
        let leftOpen: [LeftOpenCase]
        let habitLines: [HabitLineCase]
        let counts: [CountsCase]
        let marks: [MarksCase]
        let listed: [ListedCase]
        let records: [RecordCase]
        let wordFiles: [WordFileCase]
        let wordEdits: [WordEditCase]
    }

    private struct MomentCase: Decodable
    {
        let name: String, epoch: Int, zone: String, dayStart: Int, day: String, dayMinute: Int
    }

    private struct WeekdayCase: Decodable
    {
        let day: String, monday0: Int
    }

    private struct LineCase: Decodable
    {
        let text: String, name: String?, days: String?, minute: Int?, written: String?
    }

    private struct HabitCase: Decodable
    {
        let id: String?, name: String, days: String, minute: Int?, created: String, ended: String?, since: String?, why: String?

        func habit(_ spare: String = "") -> Habit
        {
            Habit(id: id ?? spare, name: name, days: days, minute: minute, created: created, ended: ended, since: since, why: why)
        }
    }

    private struct EditCase: Decodable
    {
        let name: String, today: String, before: [HabitCase], text: String, after: [HabitCase]
    }

    private struct WordFileCase: Decodable
    {
        let name: String, file: String, goal: String?, habits: [HabitCase], written: String, text: String
    }

    private struct WordEditCase: Decodable
    {
        let name: String, today: String, before: [HabitCase], text: String, goal: String?, after: [HabitCase]
    }

    private struct AppliesCase: Decodable
    {
        let habit: HabitCase, day: String, applies: Bool
    }

    private struct OrderCase: Decodable
    {
        let dayStart: Int, habits: [HabitCase], ids: [String]
    }

    private struct TickCase: Decodable
    {
        let name: String, text: String, day: String, done: [String]
    }

    private struct SettingsValue: Decodable
    {
        let first: Bool, every: Bool, times: [Int], dayStart: Int, remind: Bool?, pin: Bool?, nudge: Bool?

        var settings: Settings {
            var settings = Settings()
            settings.first = first
            settings.every = every
            settings.times = times
            settings.dayStart = dayStart
            settings.remind = remind ?? true
            settings.pin = pin ?? true
            settings.nudge = nudge ?? true
            return settings
        }
    }

    private struct MomentValue: Decodable
    {
        let day: String, dayMinute: Int, epoch: Int

        var moment: Moment {
            Moment(day: day, dayMinute: dayMinute, epoch: epoch)
        }
    }

    private struct TakeoverCase: Decodable
    {
        let name: String, settings: SettingsValue, now: MomentValue, closed: MomentValue?, woke: Int?, open: Int, due: Bool
    }

    private struct NextCase: Decodable
    {
        let settings: SettingsValue, now: Int, minutes: Int
    }

    private struct SettingsCase: Decodable
    {
        let name: String, text: String, settings: SettingsValue
    }

    private struct ReminderCase: Decodable
    {
        struct Done: Decodable, Hashable
        {
            let day: String, id: String
        }

        struct Expected: Decodable, Equatable
        {
            let day: String, date: String, minute: Int, id: String
        }

        let name: String, habits: [HabitCase], done: Set<Done>, settings: SettingsValue
        let now: MomentValue, limit: Int, reminders: [Expected]
    }

    private struct LeftOpenCase: Decodable
    {
        struct Done: Decodable, Hashable
        {
            let id: String, day: String
        }

        let name: String, habits: [HabitCase], done: Set<Done>, dayStart: Int, today: String, left: [String], nudge: Bool?
    }

    private struct HabitLineCase: Decodable { let name: String, line: String, habit: HabitCase?, written: String? }
    private struct CountsCase: Decodable { let name: String, habit: HabitCase, today: String, day: String, ticked: Bool, counts: Bool }
    private struct MarksCase: Decodable
    {
        let name: String, habit: HabitCase, done: [String], today: String, until: String?, count: Int, marks: String
    }

    private struct ListedCase: Decodable
    {
        let name: String, habits: [HabitCase], done: [String], keep: [String]?, dayStart: Int, day: String, today: String
        let ids: [String]
    }

    private struct RecordCase: Decodable
    {
        struct Done: Decodable, Hashable { let id: String, day: String }
        struct Row: Decodable, Equatable { let id: String, name: String, marks: String, since: String?, ended: String? }
        let name: String, habits: [HabitCase], done: Set<Done>, today: String, count: Int, rows: [Row]
    }

    private static let data = try! Data(contentsOf: URL(filePath: #filePath)
        .appending(path: "../../../../spec/vectors.json").standardized)
    private let all = try! JSONDecoder().decode(Vectors.self, from: data)

    @Test func everyGroupIsTested() throws
    {
        let groups = try #require(JSONSerialization.jsonObject(with: Self.data) as? [String: Any]).keys
        #expect(Set(groups) == [
            "moments", "weekdays", "lines", "edits", "applies", "order", "ticks", "takeover", "next", "settings",
            "reminders", "leftOpen", "habitLines", "counts", "marks", "listed", "records", "wordFiles", "wordEdits",
        ])
    }

    @Test func moments() throws
    {
        for item in all.moments {
            let zone = try #require(TimeZone(identifier: item.zone))
            let moment = Moment(Date(timeIntervalSince1970: TimeInterval(item.epoch)), timeZone: zone, dayStart: item.dayStart)
            #expect(moment == Moment(day: item.day, dayMinute: item.dayMinute, epoch: item.epoch), "\(item.name)")
        }
    }

    @Test func weekdays()
    {
        for item in all.weekdays {
            #expect(Day.weekday(item.day) == item.monday0, "\(item.day)")
        }
    }

    @Test func lines()
    {
        for item in all.lines {
            let line = ListText.read(item.text)
            let expected = item.name.map { ListText.Line(name: $0, days: item.days!, minute: item.minute) }
            #expect(line == expected, "\(item.text)")
            #expect(line.map(ListText.write) == item.written, "\(item.text)")
            if let line {
                #expect(ListText.read(ListText.write(line)) == line, "\(item.text) survives a second reading")
            }
        }
    }

    @Test func edits()
    {
        for item in all.edits {
            let before = item.before.map { $0.habit() }
            let after = ListText.apply(item.text, to: before, today: item.today)
            #expect(after.count == item.after.count, "\(item.name)")
            for (habit, expected) in zip(after, item.after) {
                #expect(habit == expected.habit(habit.id), "\(item.name)")
                if expected.id == nil {
                    #expect(habit.id.wholeMatch(of: /[0-9a-f]{8}/) != nil, "\(item.name)")
                }
            }
            #expect(Set(after.map(\.id)).count == after.count, "\(item.name)")
        }
    }

    @Test func wordFiles() throws
    {
        #expect(!all.wordFiles.isEmpty)
        for item in all.wordFiles {
            let folder = try TestFolder()
            try folder.write("habits.tsv", item.file)
            let store = try folder.store()
            #expect(store.goal == item.goal, "\(item.name)")
            #expect(store.habits == item.habits.map { $0.habit() }, "\(item.name)")
            #expect(HabitFile(habits: store.habits, goal: store.goal).text == item.written, "\(item.name)")
            #expect(store.text == item.text, "\(item.name)")
        }
    }

    @Test func wordEdits()
    {
        #expect(!all.wordEdits.isEmpty)
        for item in all.wordEdits {
            let list = ListText.readList(item.text)
            let after = ListText.apply(list, to: item.before.map { $0.habit() }, today: item.today)
            #expect(list.goal == item.goal, "\(item.name)")
            #expect(after.count == item.after.count, "\(item.name)")
            for (habit, expected) in zip(after, item.after) {
                #expect(habit == expected.habit(habit.id), "\(item.name)")
            }
        }
    }

    @Test func applies()
    {
        for item in all.applies {
            #expect(item.habit.habit().applies(on: item.day) == item.applies, "\(item.habit) on \(item.day)")
        }
    }

    @Test func order()
    {
        for item in all.order {
            #expect(Habit.ordered(item.habits.map { $0.habit() }, dayStart: item.dayStart).map(\.id) == item.ids)
        }
    }

    @Test func ticks() throws
    {
        for item in all.ticks {
            let folder = try TestFolder()
            try folder.write("ticks-\(item.day.prefix(7)).tsv", item.text)
            let store = try folder.store()
            let done = try "abcde".map(String.init).filter { try store.isDone($0, on: item.day) }
            #expect(done == item.done, "\(item.name)")
        }
    }

    @Test func takeover()
    {
        for item in all.takeover {
            let due = Takeover.isDue(
                item.settings.settings,
                now: item.now.moment,
                closed: item.closed?.moment,
                woke: item.woke,
                open: item.open
            )
            #expect(due == item.due, "\(item.name)")
        }
    }

    @Test func next()
    {
        for item in all.next {
            #expect(Takeover.minutesToNext(item.settings.settings, now: item.now) == item.minutes)
        }
    }

    @Test func reminders()
    {
        for item in all.reminders {
            let next = Reminder.next(
                item.habits.map { $0.habit() },
                settings: item.settings.settings,
                now: item.now.moment,
                limit: item.limit,
                isDone: { id, day in item.done.contains(.init(day: day, id: id)) }
            )
            let found = next.map { ReminderCase.Expected(day: $0.day, date: $0.date, minute: $0.minute, id: $0.habit.id) }
            #expect(found == item.reminders, "\(item.name)")
        }
    }

    @Test func leftOpen()
    {
        #expect(!all.leftOpen.isEmpty)
        for item in all.leftOpen {
            let found = Habit.leftOpen(
                item.habits.map { $0.habit() }, today: item.today, dayStart: item.dayStart,
                nudge: item.nudge ?? true,
                isDone: { id, day in item.done.contains(.init(id: id, day: day)) }
            ).map(\.id)
            #expect(found == item.left, "\(item.name)")
        }
    }

    @Test func settings()
    {
        for item in all.settings {
            var settings = Settings(reading: item.text)
            #expect(Settings(reading: settings.text) == settings, "\(item.name)")
            settings.unknown = []
            #expect(settings == item.settings.settings, "\(item.name)")
        }
    }

    @Test func habitLines()
    {
        for item in all.habitLines {
            let habit = Habit(line: Substring(item.line))
            #expect(habit == item.habit?.habit(), "\(item.name)")
            if let written = item.written {
                #expect(habit?.line == written + "\n", "\(item.name)")
            }
        }
    }

    @Test func counts()
    {
        for item in all.counts {
            #expect(item.habit.habit().counts(on: item.day, today: item.today, ticked: item.ticked) == item.counts, "\(item.name)")
        }
    }

    @Test func marks()
    {
        for item in all.marks {
            let marks = item.habit.habit().marks(today: item.today, count: item.count, until: item.until) {
                item.done.contains($0)
            }
            #expect(marks == item.marks, "\(item.name)")
        }
    }

    @Test func listed()
    {
        #expect(!all.listed.isEmpty)
        for item in all.listed {
            let found = Habit.listed(
                item.habits.map { $0.habit() }, on: item.day, today: item.today, dayStart: item.dayStart,
                keep: Set(item.keep ?? []), isDone: { item.done.contains($0) }
            ).map(\.id)
            #expect(found == item.ids, "\(item.name)")
        }
    }

    @Test func records()
    {
        #expect(!all.records.isEmpty)
        for item in all.records {
            let rows = Habit.record(item.habits.map { $0.habit() }, today: item.today, count: item.count) { id, day in
                item.done.contains(.init(id: id, day: day))
            }.map { RecordCase.Row(id: $0.id, name: $0.name, marks: $0.marks, since: $0.since, ended: $0.ended) }
            #expect(rows == item.rows, "\(item.name)")
        }
    }
}
