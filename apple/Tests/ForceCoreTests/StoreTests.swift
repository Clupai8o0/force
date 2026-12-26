@testable import ForceCore
import Foundation
import Testing

/// A folder of its own, deleted with the test.
final class TestFolder
{
    let url: URL

    init() throws
    {
        url = FileManager.default.temporaryDirectory.appending(path: "force-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit
    {
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        try? FileManager.default.removeItem(at: url)
    }

    func store() throws -> Store
    {
        try Store(folder: url)
    }

    func write(_ name: String, _ text: String) throws
    {
        try Data(text.utf8).write(to: url.appending(path: name))
    }

    func read(_ name: String) throws -> String
    {
        try String(contentsOf: url.appending(path: name), encoding: .utf8)
    }
}

struct StoreTests
{
    private let folder = try! TestFolder()
    private let day = "2026-12-25"

    @Test func missingFolderIsEmpty() throws
    {
        let store = try Store(folder: folder.url.appending(path: "not/there"))
        #expect(store.habits.isEmpty)
        #expect(store.settings == Settings())
        #expect(store.closed == nil && store.woke == nil && store.text.isEmpty)
        try store.save(text: "Gym", today: day)
        #expect(try Store(folder: folder.url.appending(path: "not/there")).text == "Gym")
    }

    @Test func listSurvivesReopening() throws
    {
        let text = "Weigh-in @ 07:00\nGym @ mon-fri\nPost @ X\nWater"
        let store = try folder.store()
        try store.save(text: text, today: day)
        #expect(store.text == text)
        #expect(try folder.store().habits == store.habits)
    }

    @Test func sinceSurvivesSavingAndReopening() throws
    {
        try folder.write("habits.tsv", "a\t1111111\t-\t2026-12-01\t-\t2026-12-20\tGym\n")
        let store = try folder.store()
        try store.save(text: "Gym", today: day)
        #expect(try folder.store().habits.first?.since == "2026-12-20")
    }

    @Test func legacyHabitLinesReadAndNextSaveWritesSevenFields() throws
    {
        try folder.write("habits.tsv", "a\t1111111\t-\t2026-12-01\t-\tGym\n")
        let store = try folder.store()
        #expect(store.habits.first?.name == "Gym")
        #expect(store.habits.first?.since == nil)
        try store.save(text: "Gym", today: day)
        #expect(try folder.read("habits.tsv") == "a\t1111111\t-\t2026-12-01\t-\t-\tGym\n")
    }

    @Test func marksReadAcrossMonthFiles() throws
    {
        let store = try folder.store()
        try folder.write("habits.tsv", "a\t1111111\t-\t2026-11-01\t-\t-\tGym\n")
        let habit = try folder.store().habits[0]
        try store.tick(habit.id, on: "2026-11-30", done: true, at: 1)
        try store.tick(habit.id, on: "2026-12-01", done: true, at: 2)
        #expect(try folder.store().marks(for: habit, today: "2026-12-01", count: 3) == "oxx")
    }

    @Test func anEarlierDayIsSeenFromToday() throws
    {
        // Gym went from Friday only to every day on the 24th. Floss never changed.
        try folder.write("habits.tsv", "a\t1111111\t-\t2026-12-01\t-\t2026-12-24\tGym\nb\t1111111\t-\t2026-12-01\t-\t-\tFloss\n")
        try folder.write("ticks-2026-12.tsv", "2026-12-21\ta\t1\t1\n")
        let store = try folder.store()
        let gym = store.habits[0]
        #expect(try store.items(on: "2026-12-22", today: day).map(\.id) == ["b"])
        #expect(try store.items(on: "2026-12-21", today: day).map(\.id) == ["a", "b"])
        #expect(try store.items(on: "2026-12-21", today: day).map(\.done) == [true, false])
        #expect(try store.items(on: "2026-12-24", today: day).map(\.id) == ["a", "b"])
        #expect(try store.items(on: day).map(\.id) == ["a", "b"])
        #expect(try store.marks(for: gym, today: day, count: 7, until: "2026-12-22") == "-----x-")
        #expect(try store.marks(for: gym, today: day, count: 7) == "--x--oo")
    }

    @Test func aTickTakenOffAnEarlierDayLeavesItsRowWhileShown() throws
    {
        try folder.write("habits.tsv", "a\t1111111\t-\t2026-12-01\t-\t2026-12-24\tGym\nb\t1111111\t-\t2026-12-01\t-\t-\tFloss\n")
        try folder.write("ticks-2026-12.tsv", "2026-12-21\ta\t1\t1\n")
        let store = try folder.store()
        let shown = Set(try store.items(on: "2026-12-21", today: day).map(\.id))
        try store.tick("a", on: "2026-12-21", done: false, at: 2)
        // The screen that showed it keeps it, open, so the tick can go back on.
        #expect(try store.items(on: "2026-12-21", today: day, keep: shown).map(\.id) == ["a", "b"])
        #expect(try store.items(on: "2026-12-21", today: day, keep: shown).map(\.done) == [false, false])
        // Anything that shows the day afresh does not.
        #expect(try store.items(on: "2026-12-21", today: day).map(\.id) == ["b"])
        #expect(try store.marks(for: store.habits[0], today: day, count: 7, until: "2026-12-22") == "-------")
        // Keeping adds no habit to a day before it was made.
        #expect(try store.items(on: "2026-11-30", today: day, keep: shown).isEmpty)
    }

    @Test func savedNudgeOffDisablesLeftOpen() throws
    {
        let store = try folder.store()
        try store.save(text: "Gym", today: "2026-12-01")
        var settings = store.settings
        settings.nudge = false
        try store.save(settings)
        #expect(try store.leftOpen(on: day).isEmpty)
        #expect(try folder.store().settings.nudge == false)
    }

    @Test func changingDaysRecordsTodayAsSince() throws
    {
        try folder.write("habits.tsv", "a\t1111100\t-\t2026-12-01\t-\t-\tGym\n")
        let store = try folder.store()
        try store.save(text: "Gym", today: day)
        #expect(store.habits[0].since == day)
        #expect(try folder.read("habits.tsv") == "a\t1111111\t-\t2026-12-01\t-\t2026-12-25\tGym\n")
    }

    @Test func ticksSurviveReopening() throws
    {
        let store = try folder.store()
        try store.save(text: "Gym\nWater", today: day)
        let (gym, water) = (store.habits[0].id, store.habits[1].id)
        try store.tick(gym, on: day, done: true, at: 100)
        try store.tick(water, on: day, done: true, at: 101)
        try store.tick(water, on: day, done: false, at: 102)
        #expect(try store.items(on: day).map(\.done) == [true, false])
        #expect(try folder.store().items(on: day).map(\.done) == [true, false])
    }

    @Test func ticksGoToTheMonthOfTheDay() throws
    {
        let store = try folder.store()
        try store.save(text: "Gym", today: "2026-11-01")
        try store.tick(store.habits[0].id, on: "2026-11-30", done: true, at: 1_798_173_000)
        #expect(try folder.read("ticks-2026-11.tsv") == "2026-11-30\t\(store.habits[0].id)\t1\t1798173000\n")
        #expect(try folder.store().isDone(store.habits[0].id, on: "2026-11-30"))
    }

    @Test func clockSetBackStillUnticks() throws
    {
        let store = try folder.store()
        try store.save(text: "Gym", today: day)
        try store.tick(store.habits[0].id, on: day, done: true, at: 500)
        try store.tick(store.habits[0].id, on: day, done: false, at: 100)
        #expect(try folder.store().isDone(store.habits[0].id, on: day) == false)
    }

    @Test func tornLastLineLosesOnlyItself() throws
    {
        try folder.write("ticks-2026-12.tsv", "\(day)\ta\t1\t100\n\(day)\tb\t")
        try folder.store().tick("c", on: day, done: true, at: 200)
        let store = try folder.store()
        #expect(try ["a", "b", "c"].map { try store.isDone($0, on: day) } == [true, false, true])
    }

    @Test func badHabitLinesAreSkipped() throws
    {
        try folder.write("habits.tsv", """
        rubbish
        a\t1111111\t420\t2026-12-01\t-\tGood
        b\t11111\t420\t2026-12-01\t-\tShort week
        c\t1111111\t9999\t2026-12-01\t-\tNo such time
        d\t1111111\t-\t2026-13-01\t-\tNo such day

        """)
        #expect(try folder.store().habits.map(\.name) == ["Good"])
    }

    @Test func unreadableFilesAreNeverWrittenOver() throws
    {
        try FileManager.default.createDirectory(at: folder.url.appending(path: "habits.tsv"), withIntermediateDirectories: true)
        #expect(throws: (any Error).self) { try folder.store() }
    }

    @Test func filesThatStopBeingReadableAreNotWrittenOver() throws
    {
        let store = try folder.store()
        try store.save(text: "Gym", today: day)
        let path = folder.url.appending(path: "habits.tsv").path
        try FileManager.default.setAttributes([.posixPermissions: 0o200], ofItemAtPath: path)
        #expect(throws: (any Error).self) { try store.save(text: "Swim", today: day) }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        #expect(try folder.store().text == "Gym")
    }

    @Test func unreadableMonthStopsTheTick() throws
    {
        let store = try folder.store()
        try store.save(text: "Gym", today: day)
        try FileManager.default.createDirectory(
            at: folder.url.appending(path: "ticks-2026-12.tsv"),
            withIntermediateDirectories: true
        )
        #expect(throws: (any Error).self) { try store.tick(store.habits[0].id, on: day, done: true, at: 1) }
        #expect(throws: (any Error).self) { try store.items(on: day) }
    }

    @Test func failedWritesChangeNothing() throws
    {
        let store = try folder.store()
        try store.save(text: "Gym", today: day)
        _ = try store.items(on: day)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.url.path)
        #expect(throws: (any Error).self) { try store.save(text: "Swim", today: day) }
        #expect(throws: (any Error).self) { try store.tick(store.habits[0].id, on: day, done: true, at: 1) }
        #expect(throws: (any Error).self) { try store.close(at: 1) }
        #expect(store.text == "Gym" && store.closed == nil)
        #expect(try store.items(on: day).map(\.done) == [false])
    }

    @Test func failedSaveKeepsGoalAndWhys() throws
    {
        let store = try folder.store()
        let text = "# Hike in March\nGym\n> My back\nFloss\n> Teeth"
        try store.save(text: text, today: day)
        let habits = store.habits
        let file = try folder.read("habits.tsv")
        #expect(try folder.store().text == text)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.url.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.url.path)
        }
        #expect(throws: (any Error).self) {
            try store.save(text: "# New goal\nGym\n> New why\nFloss", today: day)
        }
        #expect(store.goal == "Hike in March")
        #expect(store.habits == habits)
        #expect(store.text == text)
        #expect(try folder.read("habits.tsv") == file)
    }

    @Test func recordContainsNoGoalOrWhy() throws
    {
        let store = try folder.store()
        try store.save(text: "Gym", today: day)
        let before = try store.record(today: day)
        try store.save(text: "# Hike in March\nGym\n> My back", today: day)
        #expect(try store.record(today: day) == before)
        let data = try JSONEncoder().encode(store.record(today: day))
        let rows = try #require(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        #expect(Set(try #require(rows.first).keys) == ["id", "name", "marks"])
    }

    @Test func unknownSettingsAreKept() throws
    {
        try folder.write("settings.tsv", "first\t0\nsound\tbell\t3\n")
        let store = try folder.store()
        var settings = store.settings
        settings.times = [1260, 720, 1260]
        try store.save(settings)
        #expect(try folder.read("settings.tsv") == "first\t0\nevery\t0\ntimes\t720,1260\ndayStart\t240\nremind\t1\npin\t1\nnudge\t1\nsound\tbell\t3\n")
    }

    @Test func modelNamesSurviveSavingAndReopening() throws
    {
        let store = try folder.store()
        var settings = store.settings
        #expect(settings.model(.claude).isEmpty && settings.model(.gpt).isEmpty)
        settings.setModel(.claude, "claude-opus-5-5")
        settings.setModel(.gpt, "gpt-6.3-astra")
        try store.save(settings)
        let again = try folder.store()
        #expect(again.settings.model(.claude) == "claude-opus-5-5")
        #expect(again.settings.model(.gpt) == "gpt-6.3-astra")
    }

    @Test func modelNamesAreCleanedBeforeSaving() throws
    {
        let store = try folder.store()
        var settings = store.settings
        settings.setModel(.claude, "  claude opus/5.5\t")
        try store.save(settings)
        #expect(try folder.store().settings.model(.claude) == "claudeopus/5.5")
        #expect(Settings.modelName("AZaz09._:/- é☃\t") == "AZaz09._:/-")
    }

    @Test func modelNamesAreCutAt64AfterCleaning() throws
    {
        let store = try folder.store()
        var settings = store.settings
        let name = String(repeating: "a", count: 64)
        settings.setModel(.gpt, String(repeating: " ", count: 70) + name + "b")
        try store.save(settings)
        #expect(try folder.store().settings.model(.gpt) == name)
    }

    @Test(arguments: ["", " \t☃"])
    func emptyModelRemovesEveryLine(_ value: String) throws
    {
        try folder.write("settings.tsv", "claude\tfirst\nclaude\tlast\ngpt\tother\n")
        let store = try folder.store()
        var settings = store.settings
        settings.setModel(.claude, value)
        try store.save(settings)
        let again = try folder.store()
        #expect(again.settings.model(.claude).isEmpty)
        #expect(again.settings.unknown == ["gpt\tother"])
    }

    @Test func lastModelLineWins()
    {
        let settings = Settings(reading: "claude\tfirst\nclaude\tlast\n")
        #expect(settings.model(.claude) == "last")
        #expect(settings.unknown == ["claude\tfirst", "claude\tlast"])
    }

    @Test(arguments: ["", "bad name", "é", "a\tb", String(repeating: "a", count: 65)])
    func badLastModelReadsAsNone(_ value: String)
    {
        let settings = Settings(reading: "gpt\tvalid\ngpt\t\(value)\n")
        #expect(settings.model(.gpt).isEmpty)
    }

    @Test func settingOneModelKeepsOtherSettings() throws
    {
        let known = "first\t0\nevery\t1\ntimes\t0,720\ndayStart\t60\nremind\t0\npin\t0\nnudge\t0\n"
        let other = "sound\tbell\t3\nclaudex\tkeep\ngpt\tother\n"
        let original = known + "claude\tfirst\n" + other + "claude\tlast\n"
        try folder.write("settings.tsv", original)
        let store = try folder.store()
        #expect(store.settings.text == original)
        var settings = store.settings
        settings.setModel(.claude, "new")
        try store.save(settings)
        #expect(try folder.read("settings.tsv") == known + other + "claude\tnew\n")
        #expect(try folder.store().settings.model(.gpt) == "other")
    }

    /// The name an empty box shows has to be the one the engine asks.
    @Test(arguments: Settings.ModelKey.allCases)
    func shownModelIsTheEnginesOwn(key: Settings.ModelKey) throws
    {
        let engine = try String(contentsOf: URL(filePath: #filePath)
            .appending(path: "../../../../engine/cli.js").standardized, encoding: .utf8)
        #expect(engine.contains("|| \"\(key.shown)\","))
    }

    @Test func closeAndWakeSurviveReopening() throws
    {
        let store = try folder.store()
        try store.wake(at: 10)
        try store.close(at: 20)
        let again = try folder.store()
        #expect(again.woke == 10 && again.closed == 20)
    }

    @Test func wakeKeepsTheLatestAndDropsOneFromTheFuture() throws
    {
        let store = try folder.store()
        try store.wake(at: 1000)
        try store.wake(at: 970)
        #expect(store.woke == 1000)
        try store.wake(at: 90000)
        try store.wake(at: 2000)
        #expect(try folder.store().woke == 2000)
    }

    @Test func dueUntilClosedThenAgainAtTheSetTime() throws
    {
        let zone = try #require(TimeZone(identifier: "Australia/Melbourne"))
        let store = try folder.store()
        let morning = Date(timeIntervalSince1970: 1_798_146_000) // 25 December 2026, 08:00
        #expect(try store.isDue(now: morning, timeZone: zone) == false)
        try store.save(text: "Gym", today: day)
        #expect(try store.isDue(now: morning, timeZone: zone))
        try store.close(at: Int(morning.timeIntervalSince1970))
        #expect(try store.isDue(now: morning + 60, timeZone: zone) == false)
        #expect(try store.isDue(now: morning + 13 * 3600, timeZone: zone))
        try store.tick(store.habits[0].id, on: day, done: true, at: 1_798_146_100)
        #expect(try store.isDue(now: morning + 13 * 3600, timeZone: zone) == false)
        #expect(try store.isDue(now: morning + 24 * 3600, timeZone: zone))
    }

    @Test func namesAreCleaned() throws
    {
        let store = try folder.store()
        try store.save(text: "Walk\tafter\u{7}  meals\u{2028}Water", today: day)
        #expect(store.habits.map(\.name) == ["Walk after meals", "Water"])
        #expect(try folder.store().habits == store.habits)
    }
}
