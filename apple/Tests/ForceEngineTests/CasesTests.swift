@testable import ForceEngine
import Foundation
import Testing

private struct EngineCase: Sendable, CustomStringConvertible
{
    let group: String, name: String
    let data: Data
    var description: String { "\(group): \(name)" }
}

private func engineCases() throws -> [EngineCase]
{
    let shared = URL(filePath: #filePath).appending(path: "../../../../engine/cases.json").standardized
    var files = [shared]
    if let path = ProcessInfo.processInfo.environment["FORCE_ENGINE_MORE_CASES"] {
        files.append(URL(filePath: path))
    }
    var cases: [EngineCase] = []
    for file in files {
        let root = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        for group in ["days", "records", "findings", "lines", "reviews", "talks", "long", "checks"] {
            guard let values = root[group] else {
                continue
            }
            let rows = try #require(values as? [[String: Any]], "\(group) must be a group of cases")
            for row in rows {
                let name = row["name"] as? String ?? row["day"] as? String ?? "unnamed"
                cases.append(EngineCase(group: group, name: name, data: try JSONSerialization.data(withJSONObject: row)))
            }
        }
    }
    return cases
}

struct CasesTests
{
    private func record(_ value: [String: Any]) throws -> EngineRecord
    {
        let today = try #require(value["today"] as? String)
        let rows = try #require(value["habits"] as? [[String: Any]])
        let habits = try rows.map { habit in
            EngineHabit(id: try #require(habit["id"] as? String), name: try #require(habit["name"] as? String),
                marks: try #require(habit["marks"] as? String), since: habit["since"] as? String, ended: habit["ended"] as? String)
        }
        return EngineRecord(today: today, habits: habits)
    }

    private func finding(_ value: [String: Any]) throws -> Finding
    {
        Finding(kind: try #require(value["kind"] as? String), id: try #require(value["id"] as? String),
            name: try #require(value["name"] as? String), days: try #require(value["days"] as? [String]),
            before: value["before"] as? String, ticked: try #require(value["ticked"] as? [String]),
            key: try #require(value["key"] as? String))
    }

    @Test(arguments: try engineCases())
    fileprivate func shared(_ item: EngineCase) throws
    {
        let value = try #require(JSONSerialization.jsonObject(with: item.data) as? [String: Any])
        let label = "\(item.group): \(item.name)"
        switch item.group {
        case "days":
            let day = try #require(value["day"] as? String)
            #expect(Days.weekday(day) == value["weekday"] as? String, "\(label)")
            #expect(Days.short(day) == value["short"] as? String, "\(label)")
            #expect(Days.long(day) == value["long"] as? String, "\(label)")
            #expect(Days.full(day) == value["full"] as? String, "\(label)")
            #expect(Days.back(day, try #require(value["back"] as? Int)) == value["is"] as? String, "\(label)")
            #expect(Days.isDay(day), "\(label)")
        case "records":
            if let error = value["error"] as? String {
                #expect(throws: RecordError(message: error), "\(label)") {
                    try EngineRecord(json: value["value"])
                }
            } else {
                let expected = try record(#require(value["record"] as? [String: Any]))
                #expect(try EngineRecord(json: value["value"]) == expected, "\(label)")
            }
        case "findings":
            let expected = try #require(value["findings"] as? [[String: Any]]).map(finding)
            #expect(try Findings.all(record(value)) == expected, "\(label)")
        case "lines":
            let record = try record(value)
            let found = try #require(Findings.pick(record), "\(label)")
            #expect(found.key == value["key"] as? String, "\(label)")
            #expect(Findings.lineFacts(record, found) == value["facts"] as? String, "\(label)")
            #expect(Fallback.line(record, found) == value["fallback"] as? String, "\(label)")
        case "reviews":
            let record = try record(value)
            let span = try #require(value["span"] as? Int)
            #expect(Findings.reviewFacts(record, span: span) == value["facts"] as? String, "\(label)")
            #expect(Fallback.review(record, span: span) == value["fallback"] as? String, "\(label)")
        case "talks":
            #expect(try Findings.talkFacts(record(value)) == value["facts"] as? String, "\(label)")
        case "long":
            let of = try #require(value["of"] as? String)
            let facts = try #require(value["facts"] as? String)
            let message = String(repeating: of, count: try #require(value["message"] as? Int))
            let said = try #require(value["said"] as? [[String: Any]]).map { turn in
                Turn(who: try #require(Turn.Who(rawValue: turn["who"] as? String ?? "")),
                    text: String(repeating: of, count: try #require(turn["times"] as? Int)))
            }
            let kept = Prompt.recent(facts: facts, said: said, message: message)
            #expect(kept == said.suffix(try #require(value["kept"] as? Int)), "\(label)")
            #expect(Prompt.talkAsk(facts: facts, said: kept, message: message).utf16.count == value["length"] as? Int, "\(label)")
        case "checks":
            let askName = try #require(value["ask"] as? String)
            let ask = try #require(Ask(rawValue: askName))
            let actual = Check.check(ask, try #require(value["text"] as? String),
                facts: try #require(value["facts"] as? String), names: try #require(value["names"] as? [String]))
            let expected = CheckResult(ok: try #require(value["ok"] as? Bool), why: value["why"] as? String, what: value["what"] as? String)
            #expect(actual == expected, "\(label)")
        default:
            Issue.record("Untested group: \(label)")
        }
    }

    @Test func everyGroupIsTested() throws
    {
        let path = URL(filePath: #filePath).appending(path: "../../../../engine/cases.json").standardized
        let root = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: path)) as? [String: Any])
        // `notes` is run by its own test.
        #expect(Set(root.keys) == ["days", "records", "findings", "lines", "reviews", "talks", "long", "checks", "notes"])
    }

    @Test func notes() throws
    {
        let path = URL(filePath: #filePath).appending(path: "../../../../engine/cases.json").standardized
        let root = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: path)) as? [String: Any])
        let rows = try #require(root["notes"] as? [[String: Any]])
        for row in rows {
            let askName = try #require(row["ask"] as? String)
            let ask = try #require(Ask(rawValue: askName))
            #expect(Notes.words(ask, why: row["why"] as? String, server: row["server"] as? Bool ?? false) == row["words"] as? String,
                "\(row["name"] as? String ?? "unnamed")")
        }
    }

    @Test func invalidDays()
    {
        for text in ["2026-2-03", "2026/02/03", "2026-02-30", "2026-13-01", "2026-01-00"] {
            #expect(!Days.isDay(text), "\(text)")
        }
        #expect(Days.isDay("2028-02-29"))
        for json in ["null", "20260228", "true"] {
            let value = try? JSONSerialization.jsonObject(with: Data(json.utf8), options: [.fragmentsAllowed])
            #expect(throws: RecordError(message: "bad record: today")) { try EngineRecord(json: value) }
        }
    }

    @Test func joinsLists()
    {
        #expect(Days.join([]) == "")
        #expect(Days.join(["A"]) == "A")
        #expect(Days.join(["A", "B"]) == "A and B")
        #expect(Days.join(["A", "B", "C"]) == "A, B and C")
    }

    @Test func promptRulesMatchReference() throws
    {
        let path = URL(filePath: #filePath).appending(path: "../../../../engine/prompt.js").standardized
        let source = try String(contentsOf: path, encoding: .utf8)
        let start = try #require(source.range(of: "export const rules = `"))
        let end = try #require(source.range(of: "`;", range: start.upperBound..<source.endIndex))
        #expect(Prompt.rules.utf8.elementsEqual(source[start.upperBound..<end.lowerBound].utf8))
    }

    @Test func uncheckedRecordsAndExtremeSpans()
    {
        let record = EngineRecord(today: "2026-12-25", habits: [
            EngineHabit(id: "a", name: "Floss", marks: "xxxxxxxo"),
            EngineHabit(id: "b", name: "Read", marks: "xo"),
            EngineHabit(id: "c", name: "Gym", marks: ""),
        ])
        #expect(Findings.reviewFacts(record, span: Int.min) == nil)
        #expect(Findings.reviewFacts(record, span: Int.max) == Findings.reviewFacts(record, span: 7))
        #expect(Findings.all(record).isEmpty)
        #expect(Findings.talkFacts(EngineRecord(today: record.today, habits: [])).hasPrefix("Today is"))
        #expect(!Days.back(record.today, Int.min).isEmpty)
        #expect(!Days.back(record.today, Int.max).isEmpty)
    }

    @Test func literalApostrophesBesideCombiningMarks()
    {
        let result = Check.check(.line, "A’\u{301}B", facts: "A'\u{301}B", names: ["A'\u{301}B"])
        #expect(result == CheckResult(ok: true, why: nil, what: nil))
    }
}
