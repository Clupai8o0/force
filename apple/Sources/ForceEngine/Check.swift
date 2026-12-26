import Foundation

public enum Ask: String, Sendable
{
    case line, review, talk
}

public struct CheckResult: Equatable, Sendable
{
    public let ok: Bool
    public let why: String?
    public let what: String?
}

// This checks the words against the facts, not whether the sentence is true.
public enum Check: Sendable
{
    private static let numberWords: [String: String] = [
        "zero": "0", "two": "2", "three": "3", "four": "4", "five": "5",
        "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10",
        "eleven": "11", "twelve": "12", "thirteen": "13", "fourteen": "14", "fifteen": "15",
        "sixteen": "16", "seventeen": "17", "eighteen": "18", "nineteen": "19", "twenty": "20",
        "thirty": "30", "forty": "40", "fifty": "50", "sixty": "60", "seventy": "70",
        "eighty": "80", "ninety": "90", "hundred": "100", "thousand": "1000", "third": "3",
        "fourth": "4", "fifth": "5", "sixth": "6", "seventh": "7", "eighth": "8",
        "ninth": "9", "tenth": "10", "eleventh": "11", "twelfth": "12", "thirteenth": "13",
        "fourteenth": "14", "fifteenth": "15", "sixteenth": "16", "seventeenth": "17", "eighteenth": "18",
        "nineteenth": "19", "twentieth": "20", "thirtieth": "30", "fortieth": "40", "fiftieth": "50",
        "sixtieth": "60", "seventieth": "70", "eightieth": "80", "ninetieth": "90", "hundredth": "100",
        "thousandth": "1000", "dozen": "12", "fortnight": "14", "couple": "2", "twice": "2",
        "double": "2", "thrice": "3", "triple": "3", "quadruple": "4", "doubled": "2",
        "tripled": "3", "quadrupled": "4", "half": "half", "halves": "half", "halved": "half",
        "halfway": "half", "quarter": "quarter", "quarters": "quarter", "quarterly": "quarter", "dozens": "dozens",
        "hundreds": "hundreds", "thousands": "thousands", "million": "million", "millions": "million", "billion": "billion",
        "billions": "billion",
    ]
    private static let dayNames: [String: String] = [
        "mon": "monday", "tue": "tuesday", "tues": "tuesday", "wed": "wednesday", "weds": "wednesday",
        "thu": "thursday", "thur": "thursday", "thurs": "thursday", "fri": "friday", "sat": "saturday",
        "sun": "sunday", "january": "january", "february": "february", "march": "march", "april": "april",
        "june": "june", "july": "july", "august": "august", "september": "september", "october": "october",
        "november": "november", "december": "december", "jan": "january", "feb": "february", "mar": "march",
        "apr": "april", "jun": "june", "jul": "july", "aug": "august", "sep": "september",
        "sept": "september", "oct": "october", "nov": "november", "dec": "december", "christmas": "christmas",
        "xmas": "christmas", "easter": "easter", "halloween": "halloween", "thanksgiving": "thanksgiving", "yesterday": "yesterday",
        "weekdays": "weekdays", "nightly": "night", "hr": "hour", "hrs": "hour", "min": "minute",
        "mins": "minute", "valentine": "valentine", "valentines": "valentine", "hanukkah": "hanukkah", "diwali": "diwali",
        "eid": "eid", "ramadan": "ramadan", "passover": "passover", "dashain": "dashain", "tihar": "tihar",
    ]
    private static let tens = ["twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
    private static let weekdays = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
    private static let parts = ["morning", "afternoon", "evening", "night", "tonight", "midnight", "noon", "midday", "dawn", "dusk", "sunrise", "sunset", "lunchtime", "bedtime", "overnight", "daytime", "nighttime", "weekend", "weeknight", "midweek", "hour", "minute", "bed", "breakfast", "lunch", "dinner", "supper"]
    private static let capitalOnly = ["march", "mar", "wed", "weds", "sat", "sun"]
    private static let banned = ["great job", "good job", "well done", "nice work", "keep it up", "keep going", "you've got this", "you got this", "proud", "congrat", "amazing", "awesome", "fresh start", "don't be too hard on yourself", "that's okay", "that's ok", "it's okay", "it's ok", "no worries", "%", "percent", "score", "grade", "streak", "you feel", "you're feeling", "you are feeling", "you must be", "you seem", "deprioriti", "miscalibrat", "optimi", "leverage", "robust", "retire a claim", "as an ai", "i'm here", "i am here"]
    private static let advice = ["you should", "you need to", "try to", "make sure", "remember to", "tomorrow"]

    private static let before = #"(?<![\p{L}\p{N}])"#
    private static let after = #"(?![\p{L}\p{N}])"#
    private static let joins = #"\- \t\n\r\u00a0\u2009\u202f\u2013"#
    private static let gap = "[\(joins),/]{1,3}"
    // JavaScript's end anchor does not accept a final line ending.
    private static let end = #"\z"#
    private static let dateBeforeMay = #"\p{Nd}(?:[Ss][Tt]|[Nn][Dd]|[Rr][Dd]|[Tt][Hh])?"# + gap + "(?:[Oo][Ff]\(gap))?" + end
    private static let dateAfterMay = #"\A"# + gap + "(?:[Tt][Hh][Ee]\(gap))?" + #"\p{Nd}"#
    private static let wordBeforeMay = #"[\p{L}\p{N}][ \t\u00a0\u2009\u202f]{1,3}"# + end
    private static let oclock = "[Oo]'?[Cc][Ll][Oo][Cc][Kk]"
    private static let clockWord = #"(?:(?:[AaPp]\.[Mm]\.?|[AaPp][Mm]|[Hh](?:\p{Nd}{2})?)"# + after + "|" + oclock + ")"
    private static let clocks = #"\p{Nd}{1,2}:\p{Nd}{2}(?:["# + joins + "]{0,3}" + clockWord + ")?|"
        + #"(?<!\p{Nd})\p{Nd}+["# + joins + "]{0,3}" + clockWord
        + "|" + before + #"(?:[AaPp]\.[Mm]\.?|[AP]M|[Pp][Mm])"# + after
        + "|" + before + oclock
    private static let twoWords = [
        (before + "[Nn][Ee][Ww][\(joins)]{1,3}[Yy][Ee][Aa][Rr]", "newyear"),
        (before + "[Bb][Oo][Xx][Ii][Nn][Gg][\(joins)]{1,3}[Dd][Aa][Yy]", "boxingday"),
        (before + #"[Mm][Ii][Dd][\u2013-][Ww][Ee][Ee][Kk]"#, "midweek"),
        (before + #"[Ww][Ee][Ee][Kk][\u2013-][Ee][Nn][Dd][Ss]?"# + after, "weekend"),
    ]

    private static func matches(_ pattern: String, _ text: String) -> [NSTextCheckingResult]
    {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return []
        }
        return regex.matches(in: text, range: NSRange(location: 0, length: text.utf16.count))
    }

    private static func has(_ pattern: String, _ text: String) -> Bool
    {
        !matches(pattern, text).isEmpty
    }

    private static func replace(_ pattern: String, _ text: String, _ value: String) -> String
    {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return text
        }
        return regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: text.utf16.count), withTemplate: value)
    }

    private static func plain(_ text: String) -> String
    {
        let value = text as NSString
        return value.replacingOccurrences(of: "’", with: "'", options: .literal, range: NSRange(location: 0, length: value.length))
    }

    // Equal lengths keep their first-seen order, as JavaScript's stable sort does.
    private static func finder(_ names: [String]) -> String?
    {
        var unique: [String] = []
        for name in names where !name.isEmpty {
            if !unique.contains(where: { EngineText.same($0, name) }) {
                unique.append(name)
            }
        }
        let sorted = unique.enumerated().sorted {
            let a = $0.element.utf16.count, b = $1.element.utf16.count
            return a == b ? $0.offset < $1.offset : a > b
        }.map { NSRegularExpression.escapedPattern(for: $0.element) }
        return sorted.isEmpty ? nil : before + "(?:" + sorted.joined(separator: "|") + ")" + after
    }

    private static func numberOf(_ low: String) -> String?
    {
        if let value = numberWords[low] {
            return value
        }
        for (end, put) in [("ies", "y"), ("es", ""), ("s", "")] {
            if low.hasSuffix(end), let value = numberWords[String(low.dropLast(end.count)) + put] {
                return value
            }
        }
        return nil
    }

    private static func numbers(_ text: String) -> [(String, String)]
    {
        var found: [(String, String)] = []
        for match in matches(#"\p{Nd}+(?:[.,]\p{Nd}+)*|[\p{No}\p{Nl}]|[A-Za-z]+"#, text) {
            let token = (text as NSString).substring(with: match.range)
            let low = token.lowercased()
            if has(#"\A\p{Nd}"#, token) {
                found.append((token, replace(#"\A0+(?=\p{Nd})"#, token, "")))
            } else if has(#"\A[\p{No}\p{Nl}]"#, token) {
                found.append((token, token))
            } else if let value = numberOf(low) {
                found.append((token, value))
            } else if low.hasSuffix("fold"), let value = numberWords[String(low.dropLast(4))] {
                found.append((token, value))
            } else if let ten = tens.first(where: { low.hasPrefix($0) }) {
                let unit = String(low.dropFirst(ten.count))
                if ["one", "first", "second"].contains(unit) || numberOf(unit) != nil {
                    found.append((token, numberWords[ten] ?? ""))
                    if let value = numberOf(unit) {
                        found.append((token, value))
                    }
                }
            }
        }
        return found
    }

    private static func dayValue(_ token: String, _ text: String, _ at: Int) -> String?
    {
        let low = token.lowercased()
        if token == "May" || token == "MAY" {
            let head = EngineText.slice(text, 0, at)
            let dated = has(dateBeforeMay, head) || has(wordBeforeMay, head)
                || has(dateAfterMay, EngineText.slice(text, at + token.utf16.count))
            return dated ? "may" : nil
        }
        if let day = dayNames[low] {
            return capitalOnly.contains(low) && !has(#"\A[A-Z]"#, token) ? nil : day
        }
        let one = low.hasSuffix("s") ? String(low.dropLast()) : low
        return weekdays.contains(one) || parts.contains(one) ? one : nil
    }

    private static func dayWords(_ text: String) -> [(String, String)]
    {
        var found: [(String, String)] = []
        for match in matches("[A-Za-z]+", text) {
            let token = (text as NSString).substring(with: match.range)
            if let value = dayValue(token, text, match.range.location) {
                found.append((token, value))
            }
        }
        for (pattern, value) in twoWords {
            for match in matches(pattern, text) {
                found.append(((text as NSString).substring(with: match.range), value))
            }
        }
        for match in matches(clocks, text) {
            let token = (text as NSString).substring(with: match.range)
            found.append((token, "clock " + replace(#"[^\p{Nd}a-z:]"#, token.lowercased(), "")))
        }
        return found
    }

    private static func unknown(_ found: [(String, String)], _ known: [(String, String)]) -> String?
    {
        let values = Set(known.map { $0.1 })
        return found.first(where: { !values.contains($0.1) })?.0
    }

    private static func shaped(_ text: String, _ ask: Ask) -> Bool
    {
        if has("[!*#`|]", text) {
            return true
        }
        if text.unicodeScalars.contains(where: {
            (0x1F000...0x1FAFF).contains($0.value) || (0x2600...0x27BF).contains($0.value)
                || (0x2B00...0x2BFF).contains($0.value) || $0.value == 0xFE0F
        }) {
            return true
        }
        let rows = text.components(separatedBy: CharacterSet(charactersIn: "\n\r\u{2028}\u{2029}"))
        if rows.contains(where: { has(#"\A[ \t]*(?:[-•]|[0-9]+[.)])[ \t]"#, $0) }) {
            return true
        }
        return (ask == .line && has(#"[\r\n]"#, text))
            || text.utf16.filter { $0 == 63 }.count > (ask == .line ? 1 : 2)
    }

    public static func check(_ ask: Ask, _ text: String, facts: String, names: [String]) -> CheckResult
    {
        func fail(_ why: String, _ what: String? = nil) -> CheckResult
        {
            CheckResult(ok: false, why: why, what: what)
        }
        let clean = EngineText.trim(plain(text))
        if clean.isEmpty {
            return fail("empty")
        }
        let limit = ask == .line ? 240 : (ask == .review ? 1800 : 900)
        if clean.utf16.count > limit {
            return fail("long")
        }
        let named = names.map(plain)
        if ask == .line && !(finder(Array(named.prefix(1))).map { has($0, clean) } ?? false) {
            return fail("name")
        }
        let theirs = finder(named)
        let rest = theirs.map { replace($0, clean, "x") } ?? clean
        let known = theirs.map { replace($0, plain(facts), "x") } ?? plain(facts)
        if shaped(rest, ask) {
            return fail("shape")
        }
        let low = rest.lowercased() as NSString
        for phrase in ask == .talk ? banned : banned + advice {
            var start = 0
            while start <= low.length {
                let range = low.range(of: phrase, options: .literal, range: NSRange(location: start, length: low.length - start))
                if range.location == NSNotFound {
                    break
                }
                let previous = range.location > 0 ? low.character(at: range.location - 1) : 0
                if range.location == 0 || !(97...122).contains(previous) {
                    return fail("banned", phrase)
                }
                start = range.location + 1
            }
        }
        if let number = unknown(numbers(rest), numbers(known)) {
            return fail("number", number)
        }
        if let day = unknown(dayWords(rest), dayWords(known)) {
            return fail("day", day)
        }
        return CheckResult(ok: true, why: nil, what: nil)
    }
}
