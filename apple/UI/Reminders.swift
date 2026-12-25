import ForceCore
import UserNotifications
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// A notification at each habit's own time, on the Mac and the iPhone (D30). `match` makes what iOS or
/// macOS holds agree with the files and the clock, so it can run after any change, any number of times.
final class Reminders: NSObject, UNUserNotificationCenterDelegate
{
    private let model: ForceModel
    private let center = UNUserNotificationCenter.current()
    /// "Done" on a reminder.
    var onDone: (_ id: String, _ day: String) async -> Void = { _, _ in }
    /// A tap on the rest of it.
    var onOpen: () -> Void = {}

    private static let habit = "habit"
    private static let done = "done"
    /// The most iOS will hold for one app.
    private static let most = 64

    init(model: ForceModel)
    {
        self.model = model
        super.init()
        center.delegate = self
        center.setNotificationCategories([UNNotificationCategory(
            identifier: Self.habit,
            actions: [UNNotificationAction(identifier: Self.done, title: "Done")],
            intentIdentifiers: []
        )])
        model.allowReminders = { [weak self] in
            Task { await self?.allow() }
        }
    }

    /// Asks the first time. After that only the system's own page can change the answer.
    func allow() async
    {
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        } else {
            Self.openSettings()
        }
        await match()
    }

    /// The first list is saved: the moment to ask.
    func ask() async
    {
        if model.settings.remind, await center.notificationSettings().authorizationStatus == .notDetermined {
            await allow()
        }
    }

    func match() async
    {
        let status = await center.notificationSettings().authorizationStatus
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let shown = await center.deliveredNotifications().map(\.request.identifier)
        // From here on nothing waits, so two of these at once still end up the same.
        model.remindersBlocked = model.settings.remind && (status == .denied || status == .notDetermined)
        // With no list to read, what is planned stays.
        guard let store = model.store, let next = try? store.reminders(now: model.now, limit: Self.most),
              let items = try? store.items(on: model.now.day) else {
            return
        }
        let wanted = Dictionary(next.map { (Self.name($0), $0) }) { first, _ in first }
        let today = model.now.day
        let open = Set(model.settings.remind ? items.filter { !$0.done }.map { item in
            [today, item.id, item.habit.minute.map(String.init) ?? "", item.habit.name]
        } : [])
        // One that came due while the Mac slept may still be on its way, so it stays.
        center.removePendingNotificationRequests(withIdentifiers: pending.filter {
            wanted[$0] == nil && !open.contains(Self.key($0))
        })
        center.removeDeliveredNotifications(withIdentifiers: shown.filter { !open.contains(Self.key($0)) })
        for (name, reminder) in wanted where !pending.contains(name) {
            add(Self.request(name, reminder))
        }
    }

    /// Doesn't wait, which is what keeps `match` in one piece.
    private func add(_ request: UNNotificationRequest)
    {
        center.add(request)
    }

    private static func request(_ name: String, _ reminder: Reminder) -> UNNotificationRequest
    {
        let content = UNMutableNotificationContent()
        content.title = reminder.habit.name
        content.sound = .default
        content.categoryIdentifier = habit
        let date = reminder.date.split(separator: "-").compactMap { Int($0) }
        let when = DateComponents(
            year: date[0], month: date[1], day: date[2],
            hour: reminder.minute / 60, minute: reminder.minute % 60
        )
        return UNNotificationRequest(
            identifier: name,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
        )
    }

    /// Everything the notification depends on, so a new name or time makes a new one.
    private static func name(_ reminder: Reminder) -> String
    {
        [reminder.day, reminder.habit.id, "\(reminder.minute)", reminder.habit.name, reminder.date]
            .joined(separator: "\t")
    }

    /// The day, the habit, its time and what it was called, out of the name.
    private static func key(_ name: String) -> [String]
    {
        name.split(separator: "\t").prefix(4).map(String.init)
    }

    private static func openSettings()
    {
        #if os(macOS)
        if let page = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(page)
        }
        #else
        if let page = URL(string: UIApplication.openNotificationSettingsURLString) {
            UIApplication.shared.open(page)
        }
        #endif
    }

    // MARK: What people do with one

    /// Also when Force is already in front. The Mac app always is, as far as macOS can tell.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions
    {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    )
    {
        let action = response.actionIdentifier
        let parts = response.notification.request.identifier.split(separator: "\t").map(String.init)
        // The async form of this method finishes off the main thread, and iOS stops the app for that.
        nonisolated(unsafe) let finish = completionHandler
        Task { @MainActor in
            await take(action, parts)
            finish()
        }
    }

    private func take(_ action: String, _ parts: [String]) async
    {
        if action == Self.done, parts.count >= 2 {
            await onDone(parts[1], parts[0])
        } else if action == UNNotificationDefaultActionIdentifier {
            onOpen()
        }
    }
}
