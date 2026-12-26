import Foundation

public struct EngineHabit: Equatable, Sendable
{
    public let id: String, name: String, marks: String
    public let since: String?, ended: String?

    public init(id: String, name: String, marks: String, since: String? = nil, ended: String? = nil)
    {
        self.id = id
        self.name = name
        self.marks = marks
        self.since = since
        self.ended = ended
    }
}

public struct RecordError: Error, Equatable, Sendable
{
    public let message: String
}

public struct EngineRecord: Equatable, Sendable
{
    public let today: String
    public let habits: [EngineHabit]

    public init(today: String, habits: [EngineHabit])
    {
        self.today = today
        self.habits = habits
    }

    public init(json: Any?) throws
    {
        guard let value = json as? [String: Any], let today = value["today"] as? String, Days.isDay(today) else {
            throw RecordError(message: "bad record: today")
        }
        guard let rows = value["habits"] as? [Any] else {
            throw RecordError(message: "bad record: habits")
        }
        var habits: [EngineHabit] = []
        let marksPattern = try! NSRegularExpression(pattern: #"\A[xo-]+\z"#)
        for (index, row) in rows.enumerated() {
            let prefix = "bad record: habit \(index + 1) "
            guard let habit = row as? [String: Any], let id = habit["id"] as? String, !id.isEmpty else {
                throw RecordError(message: prefix + "id")
            }
            guard let name = habit["name"] as? String, !name.isEmpty else {
                throw RecordError(message: prefix + "name")
            }
            guard let marks = habit["marks"] as? String, (1...366).contains(marks.utf16.count),
                  marksPattern.firstMatch(in: marks, range: NSRange(location: 0, length: marks.utf16.count)) != nil else {
                throw RecordError(message: prefix + "marks")
            }
            func day(_ key: String) throws -> String?
            {
                guard let item = habit[key], !(item is NSNull) else {
                    return nil
                }
                guard let text = item as? String, Days.isDay(text) else {
                    throw RecordError(message: prefix + key)
                }
                return text
            }
            let since = try day("since")
            let ended = try day("ended")
            habits.append(EngineHabit(id: id, name: name, marks: marks, since: since, ended: ended))
        }
        if let first = habits.first, habits.contains(where: { $0.marks.utf16.count != first.marks.utf16.count }) {
            throw RecordError(message: "bad record: length")
        }
        self.init(today: today, habits: habits)
    }
}
