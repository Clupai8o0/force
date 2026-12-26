import ForceCore
import ForceEngine
import Foundation

enum Reading
{
    static func list() -> Listed
    {
        // The same folder Force writes to. The group's own top folder holds no list.
        guard let folder = Store.shared() else {
            return .unreadable
        }
        guard Store.hasList(in: folder) else {
            return .noList
        }
        do {
            // Force can change the files while this app is open.
            let store = try Store(folder: folder)
            let today = Moment(Date(), timeZone: .current, dayStart: store.settings.dayStart).day
            let habits = try store.record(today: today).map {
                EngineHabit(id: $0.id, name: $0.name, marks: $0.marks, since: $0.since, ended: $0.ended)
            }
            return .record(EngineRecord(today: today, habits: habits))
        } catch {
            return .unreadable
        }
    }
}
