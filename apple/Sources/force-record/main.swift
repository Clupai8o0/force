// Prints the record the engine reads (spec/ENGINE.md): today, and a mark a day for each habit in
// the list file, and any model names. It only reads. Never part of an app.

import ForceCore
import Foundation

struct Row: Encodable
{
    let id: String
    let name: String
    let marks: String
    // The day its days were last changed (D35). Left out when they never were.
    let since: String?
    // The first day it was off the list (D40), left out while it is on it.
    let ended: String?
}

struct Record: Encodable
{
    let today: String
    let habits: [Row]
    let models: [String: String]?
}

func stop(_ words: String) -> Never
{
    FileHandle.standardError.write(Data("force-record: \(words)\n".utf8))
    exit(2)
}

let usage = "usage: force-record --folder PATH [--days 1 to 366] [--today YYYY-MM-DD]"
var path: String?
var today: String?
var count = 35
var words = Array(CommandLine.arguments.dropFirst())
while !words.isEmpty {
    let name = words.removeFirst()
    guard !words.isEmpty else {
        stop(usage)
    }
    let value = words.removeFirst()
    switch name {
    case "--folder":
        path = value
    case "--today":
        guard Day.weekday(value) != nil else {
            stop(usage)
        }
        today = value
    case "--days":
        guard let days = Int(value), (1 ... 366).contains(days) else {
            stop(usage)
        }
        count = days
    default:
        stop(usage)
    }
}
guard let path else {
    stop(usage)
}

// A folder that is not there is not an empty list.
var isFolder: ObjCBool = false
guard FileManager.default.fileExists(atPath: path, isDirectory: &isFolder), isFolder.boolValue else {
    stop("no folder at \(path)")
}
// Nor is a folder that Force never wrote a list in.
guard FileManager.default.fileExists(atPath: URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent("habits.tsv").path) else {
    stop("no list in \(path)")
}

do {
    let store = try Store(folder: URL(fileURLWithPath: path, isDirectory: true))
    let day = today ?? Moment(Date(), timeZone: .current, dayStart: store.settings.dayStart).day
    let rows = try store.habits.map {
        Row(id: $0.id, name: $0.name, marks: try store.marks(for: $0, today: day, count: count), since: $0.since, ended: $0.ended)
    }.filter { row in
        // Taken off the list, today or earlier, with no day on it in these marks: nothing to say.
        !((row.ended.map { $0 <= day } ?? false) && row.marks.allSatisfy { $0 == "-" })
    }
    var models: [String: String] = [:]
    for key in Settings.ModelKey.allCases {
        let name = store.settings.model(key)
        if !name.isEmpty {
            models[key.rawValue] = name
        }
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    FileHandle.standardOutput.write(try encoder.encode(Record(today: day, habits: rows, models: models.isEmpty ? nil : models)))
    FileHandle.standardOutput.write(Data("\n".utf8))
} catch {
    stop("the list in \(path) can't be read")
}
