import Foundation

// Plain calendar arithmetic keeps days independent of time zones.
public enum Days: Sendable
{
    private static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    private static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    private static let shape = try! NSRegularExpression(pattern: #"\A[0-9]{4}-[0-9]{2}-[0-9]{2}\z"#)

    private static func parts(_ text: String) -> (Int, Int, Int)?
    {
        guard shape.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) != nil else {
            return nil
        }
        let pieces = text.split(separator: "-")
        guard pieces.count == 3, let year = Int(pieces[0]), let month = Int(pieces[1]), let date = Int(pieces[2]) else {
            return nil
        }
        return (year, month, date)
    }

    public static func isDay(_ text: String) -> Bool
    {
        guard let (year, month, date) = parts(text), (1...12).contains(month) else {
            return false
        }
        let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
        let lengths = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return date >= 1 && date <= lengths[month - 1]
    }

    private static func floorDivide(_ a: Int, _ b: Int) -> Int
    {
        a / b - (a % b < 0 ? 1 : 0)
    }

    static func number(_ day: String) -> Int
    {
        guard let (year, month, date) = parts(day), isDay(day) else {
            return 0
        }
        let y = year - (month <= 2 ? 1 : 0)
        let era = floorDivide(y, 400)
        let within = y - era * 400
        let m = month + (month > 2 ? -3 : 9)
        return era * 146097 + within * 365 + within / 4 - within / 100 + (153 * m + 2) / 5 + date - 1 - 719468
    }

    public static func back(_ day: String, _ n: Int) -> String
    {
        let (value, overflow) = number(day).subtractingReportingOverflow(n)
        guard !overflow, (-4_000_000...4_000_000).contains(value) else {
            return day
        }
        let z = value + 719468
        let era = floorDivide(z, 146097)
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let date = doy - (153 * mp + 2) / 5 + 1
        let month = mp + (mp < 10 ? 3 : -9)
        let year = yoe + era * 400 + (month <= 2 ? 1 : 0)
        if (0...9999).contains(year) {
            return String(format: "%04d-%02d-%02d", year, month, date)
        }
        let extended = (year < 0 ? "-" : "+") + String(format: "%06d-%02d-%02d", abs(year), month, date)
        return EngineText.slice(extended, 0, 10)
    }

    public static func weekday(_ day: String) -> String
    {
        weekdays[((number(day) + 4) % 7 + 7) % 7]
    }

    public static func short(_ day: String) -> String
    {
        guard let (_, month, date) = parts(day), (1...12).contains(month) else {
            return ""
        }
        return "\(date) \(months[month - 1])"
    }

    public static func long(_ day: String) -> String
    {
        "\(weekday(day)) \(short(day))"
    }

    public static func full(_ day: String) -> String
    {
        "\(long(day)) \(EngineText.slice(day, 0, 4))"
    }

    public static func join(_ items: [String]) -> String
    {
        guard let last = items.last else {
            return ""
        }
        if items.count == 1 {
            return last
        }
        return "\(items.dropLast().joined(separator: ", ")) and \(last)"
    }
}

// JavaScript counts positions in UTF-16 and has its own whitespace set.
enum EngineText
{
    static func trim(_ text: String) -> String
    {
        let spaces = CharacterSet(charactersIn: "\u{9}\u{A}\u{B}\u{C}\u{D}\u{20}\u{A0}\u{1680}\u{2000}\u{2001}\u{2002}\u{2003}\u{2004}\u{2005}\u{2006}\u{2007}\u{2008}\u{2009}\u{200A}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}")
        return text.trimmingCharacters(in: spaces)
    }

    static func index(_ index: Int, count: Int) -> Int
    {
        index < 0 ? max(0, count + index) : min(index, count)
    }

    static func slice(_ text: String, _ start: Int, _ end: Int? = nil) -> String
    {
        let units = Array(text.utf16)
        let first = index(start, count: units.count)
        let last = max(first, index(end ?? units.count, count: units.count))
        return String(decoding: units[first..<last], as: UTF16.self)
    }

    static func subtract(_ a: Int, _ b: Int) -> Int
    {
        let (value, overflow) = a.subtractingReportingOverflow(b)
        return overflow ? (b < 0 ? Int.max : Int.min) : value
    }

    static func same(_ a: String, _ b: String) -> Bool
    {
        a.utf16.elementsEqual(b.utf16)
    }
}
