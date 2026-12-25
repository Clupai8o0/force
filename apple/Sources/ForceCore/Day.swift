import Foundation

/// One instant, as Force counts it: before `dayStart` it is still the day before (D8).
public struct Moment: Equatable, Sendable
{
    public let day: String
    /// Minutes since `dayStart`.
    public let dayMinute: Int
    public let epoch: Int

    public init(day: String, dayMinute: Int, epoch: Int)
    {
        self.day = day
        self.dayMinute = dayMinute
        self.epoch = epoch
    }

    public init(_ date: Date, timeZone: TimeZone, dayStart: Int)
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let clock = parts.hour! * 60 + parts.minute!
        let number = Day.number(year: parts.year!, month: parts.month!, day: parts.day!)
        day = Day.text(clock < dayStart ? number - 1 : number)
        dayMinute = Day.dayMinute(clock: clock, dayStart: dayStart)
        epoch = Int(date.timeIntervalSince1970.rounded(.down))
    }
}

/// Sums on `YYYY-MM-DD`. Plain arithmetic, so no time zone can get into it.
public enum Day
{
    /// Monday is 0. Nil when the text is not a date.
    public static func weekday(_ day: String) -> Int?
    {
        number(day).map { (($0 % 7) + 10) % 7 }
    }

    public static func adding(_ days: Int, to day: String) -> String
    {
        number(day).map { text($0 + days) } ?? day
    }

    public static func dayMinute(clock: Int, dayStart: Int) -> Int
    {
        (clock - dayStart + 1440) % 1440
    }

    /// Days since 1970-01-01. Nil when the text is not a real date.
    static func number(_ day: String) -> Int?
    {
        let parts = day.split(separator: "-", omittingEmptySubsequences: false)
        guard day.utf8.count == 10, parts.map(\.count) == [4, 2, 2],
              let year = Int(parts[0]), let month = Int(parts[1]), let date = Int(parts[2]) else {
            return nil
        }
        let number = number(year: year, month: month, day: date)
        return text(number) == day ? number : nil
    }

    // Both follow Howard Hinnant's days_from_civil: count from 1 March, so a leap day comes last.
    static func number(year: Int, month: Int, day: Int) -> Int
    {
        let year = month <= 2 ? year - 1 : year
        let era = (year >= 0 ? year : year - 399) / 400
        let yearOfEra = year - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        return era * 146_097 + yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear - 719_468
    }

    static func text(_ number: Int) -> String
    {
        let shifted = number + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shiftedMonth = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * shiftedMonth + 2) / 5 + 1
        let month = shiftedMonth < 10 ? shiftedMonth + 3 : shiftedMonth - 9
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        return "\(padded(year, 4))-\(padded(month, 2))-\(padded(day, 2))"
    }

    static func padded(_ number: Int, _ width: Int) -> String
    {
        let digits = String(number)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }
}
