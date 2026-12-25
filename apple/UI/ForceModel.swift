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
            settings = store.settings
            if message == unreadable {
                message = nil
            }
        } catch {
            items = []
            isRead = false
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
        !(store?.text.isEmpty ?? true)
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
        today = current
        load()
    }

    private func load()
    {
        guard let store else {
            return
        }
        do {
            items = try store.items(on: day)
            isRead = true
        } catch {
            items = []
            isRead = false
            message = "Couldn't read that day. Nothing has been changed."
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
        (-6 ... 0).map { offset in
            let day = Day.adding(offset, to: day)
            guard habit.applies(on: day) else {
                return .off
            }
            return (try? store?.isDone(habit.id, on: day)) == true ? .done : .missed
        }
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
