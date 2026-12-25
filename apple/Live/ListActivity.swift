import ActivityKit
import AppIntents

/// What is left today, on the Lock Screen (D30). The app fills it in; the extension only draws it.
nonisolated struct ListActivity: ActivityAttributes
{
    struct ContentState: Codable, Hashable
    {
        struct Row: Codable, Hashable, Identifiable
        {
            let id: String
            let name: String
            let time: String?
        }

        let day: String
        let open: Int
        let rows: [Row]
    }

    /// iOS takes it down eight hours after this.
    let started: Date
}

/// A tap on a habit there. iOS runs it inside the app, which says what it does.
struct TickIntent: LiveActivityIntent
{
    static let title: LocalizedStringResource = "Tick a habit"
    static let isDiscoverable = false

    @Parameter(title: "Habit") var habit: String
    @Parameter(title: "Day") var day: String

    @MainActor static var tick: (_ id: String, _ day: String) async -> Void = { _, _ in }

    init() {}

    init(habit: String, day: String)
    {
        self.habit = habit
        self.day = day
    }

    @MainActor
    func perform() async throws -> some IntentResult
    {
        await Self.tick(habit, day)
        return .result()
    }
}
