/// One habit coming up at its own time.
public struct Reminder: Equatable, Sendable
{
    /// The day it counts for.
    public let day: String
    /// The calendar date it falls on: a day later when it comes after midnight.
    public let date: String
    /// Minutes after midnight.
    public let minute: Int
    public let habit: Habit

    /// What to be reminded of next, soonest first. Only the files and the clock go in, so it can be
    /// planned again after any change (D30).
    public static func next(
        _ habits: [Habit],
        settings: Settings,
        now: Moment,
        limit: Int,
        isDone: (_ id: String, _ day: String) throws -> Bool
    ) rethrows -> [Reminder]
    {
        guard settings.remind else {
            return []
        }
        let timed = Habit.ordered(habits, dayStart: settings.dayStart).filter { $0.minute != nil }
        var next: [Reminder] = []
        for offset in 0 ..< 14 {
            let day = Day.adding(offset, to: now.day)
            for habit in timed where habit.applies(on: day) {
                guard let minute = habit.minute else {
                    continue
                }
                if offset == 0, Day.dayMinute(clock: minute, dayStart: settings.dayStart) <= now.dayMinute {
                    continue
                }
                if try isDone(habit.id, day) {
                    continue
                }
                guard next.count < limit else {
                    return next
                }
                let date = minute < settings.dayStart ? Day.adding(1, to: day) : day
                next.append(Reminder(day: day, date: date, minute: minute, habit: habit))
            }
        }
        return next
    }
}
