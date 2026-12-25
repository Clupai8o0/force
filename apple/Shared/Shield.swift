import DeviceActivity
import ForceCore
import Foundation
import ManagedSettings

/// How Force takes over on an iPhone. No app can raise itself there, so iOS puts Force's screen in
/// front of every other app instead, until the list is done or "Not now" is tapped.
/// The app and its three extensions all call this, and all of it follows from the files (D8).
enum Shield
{
    static let folder = FileManager.default
        .containerURL(forSecurityApplicationGroupIdentifier: "group.com.clupai.force")!
        .appending(path: "Force", directoryHint: .isDirectory)

    /// Puts the cover up or takes it down to match the record. Returns whether it is due.
    /// With no record to read it returns nil and whatever is there stays: a failed read is not a finished list.
    @discardableResult
    static func match(_ store: Store?) -> Bool?
    {
        guard let due = try? store?.isDue(now: Date(), timeZone: .current) else {
            return nil
        }
        ManagedSettingsStore().shield.applicationCategories = due ? .all() : nil
        return due
    }

    static func lower()
    {
        ManagedSettingsStore().shield.applicationCategories = nil
    }

    /// Asks iOS to wake Force at the start of each day and at each set time. Every span runs to the
    /// minute before it starts again, so a phone switched on hours later is still told.
    /// iOS allows 20 of these, so the new day goes first.
    static func schedule(_ settings: Settings)
    {
        let center = DeviceActivityCenter()
        let minutes = ([settings.dayStart] + settings.times.filter { $0 != settings.dayStart }).prefix(20)
        let wanted = minutes.map { (DeviceActivityName("at-\($0)"), $0) }
        let running = Set(center.activities)
        center.stopMonitoring(running.filter { name in !wanted.contains { $0.0 == name } })
        for (name, minute) in wanted where !running.contains(name) {
            let end = (minute + 1439) % 1440
            try? center.startMonitoring(name, during: DeviceActivitySchedule(
                intervalStart: DateComponents(hour: minute / 60, minute: minute % 60),
                intervalEnd: DateComponents(hour: end / 60, minute: end % 60),
                repeats: true
            ))
        }
    }
    static func unschedule()
    {
        DeviceActivityCenter().stopMonitoring()
    }
}
