import ForceCore
import Observation
import SwiftUI

/// SwiftUI has a `Settings` of its own.
typealias Settings = ForceCore.Settings

/// What the screens show. It holds no gate state: `Store` and the clock decide the takeover (D8).
@Observable
final class ForceModel
{
    enum Screen
    {
        case list, edit, settings
    }

    enum Mark
    {
        case done, missed, off
    }

    private(set) var today = ""
    private(set) var day = ""
    private(set) var items: [Item] = []
    private(set) var goal: String?
    /// Today's open habits that were not ticked the last time they were on the list (D32).
    private(set) var leftOpen: [String] = []
    @ObservationIgnored private var isTicking = false
    /// The rows shown so far for `keptDay`. On an earlier day a row stays once shown, so a tick taken
    /// off by mistake can be put back (D35). Only for the screen: nothing is saved, and it starts
    /// again with every other day.
    @ObservationIgnored private var kept: Set<String> = []
    @ObservationIgnored private var keptDay = ""
    /// False when `items` is empty only because the day couldn't be read.
    private(set) var isRead = false
    private(set) var settings = Settings()
    var screen = Screen.list
    var showsWeek = false
    var message: String?
    /// Reminders are on here but the system isn't letting them through.
    var remindersBlocked = false
    /// The set times while Settings is up. A picker passes through every hour on the way to the right
    /// one, so they are saved when it has been still for a moment, or on the way out.
    var drafts: [DraftTime] = []
    /// The engine's model names as typed in Settings (D42). Saved like the times.
    var names: [Settings.ModelKey: String] = [:]

    struct DraftTime: Identifiable, Equatable
    {
        let id = UUID()
        var minute: Int
    }

    @ObservationIgnored private(set) var store: Store?
    /// Called after the list, a tick or a setting changed, so the app can look at the takeover again.
    @ObservationIgnored var onChange: () -> Void = {}
    /// Called once, after the first list is saved: the moment to ask for whatever this device needs.
    @ObservationIgnored var onFirstList: () -> Void = {}
    @ObservationIgnored var allowReminders: () -> Void = {}
    @ObservationIgnored private let folder: URL

    init(folder: URL)
    {
        self.folder = folder
        refresh()
        goHome()
    }

    /// Reads the files again. On the iPhone another part of Force may have written to them.
    func reopen()
    {
        store = nil
        refresh()
    }

    private func open(_ folder: URL)
    {
        let unreadable = "Couldn't read your list. Nothing has been changed."
        do {
            let store = try Store(folder: folder)
            self.store = store
            goal = store.goal
            settings = store.settings
            if message == unreadable {
                message = nil
            }
        } catch {
            items = []
            goal = nil
            isRead = false
            leftOpen = []
            message = unreadable
        }
    }

    var now: Moment {
        Moment(Date(), timeZone: .current, dayStart: settings.dayStart)
    }

    var open: Int {
        items.count { !$0.done }
    }

    /// What is left today, whichever day is on screen. Nil when it can't be read, which is not the same as none.
    var openToday: Int? {
        (try? store?.items(on: now.day))?.count { !$0.done }
    }

    var hasHabits: Bool {
        store?.habits.contains { $0.ended == nil } ?? false
    }

    /// Reads the clock again. Someone looking at today moves on with it; someone looking back stays put.
    /// Files that couldn't be read are tried again.
    func refresh()
    {
        if store == nil {
            open(folder)
        }
        let current = now.day
        if day.isEmpty || day == today {
            day = current
        }
        if today != current {
            leftOpen = []
        }
        today = current
        load()
    }

    private func load()
    {
        guard let store else {
            return
        }
        if keptDay != day {
            keptDay = day
            kept = []
        }
        do {
            items = try store.items(on: day, today: today, keep: kept)
            kept.formUnion(items.map(\.id))
            isRead = true
        } catch {
            items = []
            isRead = false
            leftOpen = []
            message = "Couldn't read that day. Nothing has been changed."
            return
        }
        if !isTicking {
            lookBack()
        }
    }

    /// Only today's list says anything about last time. Not worked out again at the tick itself, or the
    /// line would change length and move the rows under the finger. It catches up at the next look.
    private func lookBack()
    {
        guard day == today, let store else {
            leftOpen = []
            return
        }
        // If the ticks can't be read the line stays as it was: no line would say nothing was left open.
        if let found = try? store.leftOpen(on: today) {
            leftOpen = found.map(\.name)
        }
    }

    /// One line the day after a miss, or nothing. It names what the ticks prove and no more (D32).
    var leftOpenLine: String? {
        let names = leftOpen
        switch names.count {
        case 0: return nil
        case 1: return "\(names[0]) was left open last time."
        case 2: return "\(names[0]) and \(names[1]) were left open last time."
        case 3: return "\(names[0]), \(names[1]) and \(names[2]) were left open last time."
        default: return "\(names[0]), \(names[1]) and \(names.count - 2) more were left open last time."
        }
    }

    // MARK: Days

    var firstDay: String {
        store?.habits.map(\.created).min() ?? today
    }

    func move(by days: Int)
    {
        let next = Day.adding(days, to: day)
        guard next <= today, next >= firstDay else {
            return
        }
        day = next
        message = nil
        load()
    }

    func goToToday()
    {
        day = now.day
        message = nil
        refresh()
    }

    /// Midday, so no time zone shift can move the name of the day.
    private var date: Date {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else {
            return Date()
        }
        let calendar = Calendar(identifier: .gregorian)
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? Date()
    }

    var weekday: String {
        date.formatted(.dateTime.weekday(.wide))
    }

    var dateLine: String {
        date.formatted(.dateTime.day().month(.wide))
    }

    func week(for habit: Habit) -> [Mark]
    {
        // A week that can't be read shows no marks: a ring would say a day was left open.
        guard let marks = try? store?.marks(for: habit, today: today, count: 7, until: day) else {
            return Array(repeating: .off, count: 7)
        }
        return marks.map { $0 == "x" ? .done : $0 == "o" ? .missed : .off }
    }

    // MARK: Changes

    func toggle(_ item: Item)
    {
        guard let store, let index = items.firstIndex(where: { $0.id == item.id }) else {
            return
        }
        let done = !items[index].done
        items[index].done = done
        do {
            try store.tick(item.id, on: day, done: done, at: now.epoch)
            message = nil
        } catch {
            items[index].done = !done
            message = "Couldn't save that tick."
        }
        isTicking = true
        defer { isTicking = false }
        onChange()
    }

    /// A tick from outside the list: a reminder or the Lock Screen.
    func tick(_ id: String, on day: String)
    {
        if (try? store?.isDone(id, on: day)) == false {
            try? store?.tick(id, on: day, done: true, at: now.epoch)
        }
        refresh()
        onChange()
    }

    /// True when the list was written. The text stays on screen when it was not.
    func save(text: String) -> Bool
    {
        guard let store else {
            return false
        }
        let isFirst = store.habits.isEmpty
        do {
            try store.save(text: text, today: now.day)
        } catch {
            message = "Couldn't save. Your list is unchanged."
            return false
        }
        message = nil
        goal = store.goal
        goHome()
        goToToday()
        if isFirst, hasHabits {
            onFirstList()
        }
        onChange()
        return true
    }

    /// The list, or the edit box when there is nothing on it yet. Not when it couldn't be read: an empty
    /// box saved then would end every habit.
    func goHome()
    {
        screen = hasHabits || store == nil ? .list : .edit
    }

    func showSavedTimes()
    {
        drafts = settings.times.map { DraftTime(minute: $0) }
    }

    /// True when there was nothing to save, or it was written. When it wasn't, the real times show again.
    @discardableResult
    func saveTimes() -> Bool
    {
        let times = Array(Set(drafts.map(\.minute))).sorted()
        if screen != .settings || times == settings.times || change({ $0.times = times }) {
            return true
        }
        showSavedTimes()
        return false
    }

    func showSavedNames()
    {
        let saved = Dictionary(uniqueKeysWithValues: Settings.ModelKey.allCases.map { ($0, settings.model($0)) })
        if names != saved {
            names = saved
        }
    }

    /// True when there was nothing to save, or it was written. Either way the boxes then show what is saved.
    @discardableResult
    func saveNames() -> Bool
    {
        guard screen == .settings else {
            return true
        }
        let keys = Settings.ModelKey.allCases
        let typed = keys.map { Settings.modelName(names[$0] ?? "") }
        let done = typed == keys.map(settings.model) || change { next in
            for (key, name) in zip(keys, typed) {
                next.setModel(key, name)
            }
        }
        showSavedNames()
        return done
    }

    /// Everything typed in Settings and not saved yet: the times and the names. True when nothing is left.
    @discardableResult
    func saveTyped() -> Bool
    {
        let times = saveTimes()
        let why = message
        let names = saveNames()
        if !times {
            // The names going in must not take away the word about the times.
            message = why
        }
        return times && names
    }

    /// True when the setting was written.
    @discardableResult
    func change(_ edit: (inout Settings) -> Void) -> Bool
    {
        guard let store else {
            return false
        }
        var next = settings
        edit(&next)
        do {
            try store.save(next)
        } catch {
            message = "Couldn't save that setting."
            return false
        }
        settings = next
        message = nil
        refresh()
        onChange()
        return true
    }
}
