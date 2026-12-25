import ActivityKit
import ForceCore
import Foundation

/// Keeps the list on the Lock Screen in step with the files (D30).
enum LiveList
{
    private static var last: Task<Void, Never>?

    /// One at a time, so two quick ticks can't arrive in the wrong order.
    static func match(_ model: ForceModel, isInFront: Bool) async
    {
        let before = last
        let task = Task {
            await before?.value
            await renew(model, isInFront: isInFront)
        }
        last = task
        await task.value
    }

    /// iOS only lets a new one start while Force is in front, or from a tap on the old one. Each lasts
    /// eight hours, so one that has been up a while gives way to a new one whenever Force is opened.
    private static func renew(_ model: ForceModel, isInFront: Bool) async
    {
        guard let store = model.store, let items = try? store.items(on: model.now.day) else {
            return
        }
        let now = model.now
        let open = items.filter { !$0.done }
        guard model.settings.pin, !open.isEmpty else {
            await end(except: nil)
            return
        }
        let left = (1440 - now.dayMinute) * 60 - now.epoch % 60
        let content = ActivityContent(
            state: ListActivity.ContentState(day: now.day, open: open.count, rows: open.prefix(3).map {
                .init(id: $0.id, name: $0.habit.name, time: $0.habit.minute.map(ListText.clock))
            }),
            staleDate: Date(timeIntervalSinceNow: TimeInterval(left))
        )
        await show(content, mayStart: isInFront)
    }

    private static func running() -> [Activity<ListActivity>]
    {
        Activity<ListActivity>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
    }

    private static func show(_ content: ActivityContent<ListActivity.ContentState>, mayStart: Bool) async
    {
        let running = running()
        let fresh = running.first { $0.attributes.started.timeIntervalSinceNow > -3600 }
        var kept = fresh ?? running.first
        if fresh == nil, mayStart {
            // Switched off for Force in iOS, this throws, and there is nothing to show.
            kept = (try? Activity.request(attributes: ListActivity(started: Date()), content: content)) ?? kept
        }
        if let kept {
            await update(kept.id, content)
        }
        await end(except: kept?.id)
    }

    private nonisolated static func update(_ id: String, _ content: ActivityContent<ListActivity.ContentState>) async
    {
        for activity in Activity<ListActivity>.activities where activity.id == id {
            await activity.update(content)
        }
    }

    private nonisolated static func end(except id: String?) async
    {
        for activity in Activity<ListActivity>.activities where activity.id != id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
