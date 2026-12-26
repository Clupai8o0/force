@testable import ForceEngine
import Foundation
import Testing

@MainActor
private final class DeskModel
{
    private(set) var calls: [String] = []
    var held = false
    var failure: ModelError?
    var reply = "Floss was left open on Wednesday and Thursday."
    private var waiting: [Int: CheckedContinuation<String, any Error>] = [:]

    var model: EngineModel {
        EngineModel(name: "claude") { _, user in
            try await self.answer(user)
        }
    }

    private func answer(_ user: String) async throws -> String
    {
        let index = calls.count
        calls.append(user)
        if let failure {
            throw failure
        }
        if !held {
            return reply
        }
        // A failed test must still release the model and every task awaiting it.
        let deadline = ContinuousClock.now.advanced(by: .seconds(15))
        return try await withCheckedThrowingContinuation { continuation in
            waiting[index] = continuation
            Task {
                try? await Task.sleep(until: deadline, clock: .continuous)
                waiting.removeValue(forKey: index)?.resume(throwing: ModelError("timeout"))
            }
        }
    }

    func release(_ index: Int, words: String? = nil)
    {
        waiting.removeValue(forKey: index)?.resume(returning: words ?? reply)
    }
}

// What a test changes after the desk has been handed a way to read it.
@MainActor
private final class Held<Value>
{
    var value: Value

    init(_ value: Value)
    {
        self.value = value
    }
}

@MainActor
struct DeskTests
{
    private func record(_ marks: String = String(repeating: "x", count: 32) + "ooo", today: String = "2026-12-25") throws -> EngineRecord
    {
        let json = #"{"today":"\#(today)","habits":[{"id":"a","name":"Floss","marks":"\#(marks)"}]}"#
        return try EngineRecord(json: JSONSerialization.jsonObject(with: Data(json.utf8)))
    }

    private func until(_ ready: () -> Bool) async throws
    {
        let deadline = ContinuousClock.now.advanced(by: .seconds(15))
        while !ready(), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(2))
        }
        try #require(ready(), "The ask did not reach the expected state before its deadline")
    }

    private func finish(_ task: Task<Void, Never>?) async throws
    {
        let task = try #require(task)
        var finished = false
        let waiter = Task {
            await task.value
            finished = true
        }
        defer { waiter.cancel() }
        try await until { finished }
    }

    private func answer(_ place: Place) throws -> Answer
    {
        guard case .words(let answer) = place else {
            Issue.record("Expected words, got \(place)")
            throw ModelError("missing answer")
        }
        return answer
    }

    @Test(arguments: [Listed.noList, .unreadable])
    func noList(_ listed: Listed)
    {
        var built = 0
        let desk = Desk(read: { listed }, models: { built += 1; return [] })
        #expect(desk.listed == nil)
        #expect(desk.front() == nil)
        #expect(desk.listed == listed)
        #expect(desk.line == .empty)
        #expect(desk.open(7) == nil)
        #expect(desk.ask("why") == nil)
        #expect(desk.talk.isEmpty)
        #expect(built == 0)
    }

    @Test func earnedLineAndRepeatedFront() async throws
    {
        let record = try record()
        let model = DeskModel()
        var reads = 0
        let desk = Desk(read: { reads += 1; return .record(record) }, models: { [model.model] })
        try await finish(desk.front())
        let first = try answer(desk.line)
        #expect(first.from == "model")
        #expect(first.text == model.reply)
        #expect(desk.front() == nil)
        #expect(desk.front() == nil)
        #expect(reads == 3)
        #expect(model.calls == [Engine.sent(record, ask: .line)])
    }

    @Test func oneAskWhileWaiting() async throws
    {
        let record = try record()
        let model = DeskModel()
        model.held = true
        var built = 0
        let desk = Desk(read: { .record(record) }, models: { built += 1; return [model.model] })
        let task = desk.front()
        #expect(desk.front() == nil)
        #expect(desk.again(nil) == nil)
        #expect(desk.line == .asking)
        try await until { model.calls.count == 1 }
        #expect(built == 1)
        model.release(0)
        try await finish(task)
        #expect(try answer(desk.line).from == "model")
    }

    @Test func changedMessageAndOldAnswer() async throws
    {
        let first = try record()
        let second = try record(today: "2026-12-26")
        let current = Held(Listed.record(first))
        let model = DeskModel()
        model.reply = "Floss was left open."
        let desk = Desk(read: { current.value }, models: { [model.model] })
        try await finish(desk.front())
        let old = desk.line
        current.value = .record(second)
        try await finish(desk.front())
        #expect(model.calls.count == 2)
        #expect(model.calls[0] != model.calls[1])
        current.value = .record(first)
        #expect(desk.front() == nil)
        #expect(desk.line == old)
        #expect(model.calls.count == 2)
    }

    @Test func nothingEarned() throws
    {
        let record = try record(String(repeating: "x", count: 35))
        var built = 0
        let desk = Desk(read: { .record(record) }, models: { built += 1; return [] })
        #expect(desk.front() == nil)
        #expect(desk.again(nil) == nil)
        #expect(desk.line == .empty)
        #expect(built == 0)
    }

    @Test func noModels() async throws
    {
        let record = try record()
        let desk = Desk(read: { .record(record) }, models: { [] })
        try await finish(desk.front())
        let line = try answer(desk.line)
        #expect(line.from == "record")
        #expect(line.why == "no key")
        #expect(desk.front() == nil)
    }

    @Test func askAgainAndForget() async throws
    {
        let record = try record()
        let model = DeskModel()
        var built = 0
        let desk = Desk(read: { .record(record) }, models: { built += 1; return [model.model] })
        try await finish(desk.front())
        try await finish(desk.again(nil))
        #expect(model.calls.count == 2)
        desk.forget()
        #expect(built == 2)
        try await finish(desk.front())
        #expect(model.calls.count == 3)
    }

    @Test func staleAskCannotRemoveNewAsk() async throws
    {
        let record = try record()
        let model = DeskModel()
        model.held = true
        let desk = Desk(read: { .record(record) }, models: { [model.model] })
        let old = desk.front()
        try await until { model.calls.count == 1 }
        desk.forget()
        let new = desk.front()
        try await until { model.calls.count == 2 }
        model.release(0, words: "Floss was left open.")
        try await finish(old)
        #expect(desk.line == .asking)
        #expect(desk.front() == nil)
        #expect(model.calls.count == 2)
        model.release(1)
        try await finish(new)
        #expect(try answer(desk.line).text == model.reply)
    }

    @Test func staleAskCannotReplaceNewAnswer() async throws
    {
        let record = try record()
        let model = DeskModel()
        model.held = true
        let desk = Desk(read: { .record(record) }, models: { [model.model] })
        let old = desk.front()
        try await until { model.calls.count == 1 }
        desk.forget()
        let new = desk.front()
        try await until { model.calls.count == 2 }
        model.release(1)
        try await finish(new)
        let shown = desk.line
        model.release(0, words: "Floss was left open.")
        try await finish(old)
        #expect(desk.line == shown)
    }

    @Test func reviewsAreSeparateAndKept() async throws
    {
        let record = try record()
        let model = DeskModel()
        let desk = Desk(read: { .record(record) }, models: { [model.model] })
        try await finish(desk.front())
        try await finish(desk.open(7))
        #expect(desk.open(7) == nil)
        try await finish(desk.open(28))
        #expect(try answer(desk.review(7)).from == "model")
        #expect(try answer(desk.review(28)).from == "model")
        #expect(model.calls.count == 3)
        #expect(model.calls[1] == Engine.sent(record, ask: .review, span: 7))
        #expect(model.calls[2] == Engine.sent(record, ask: .review, span: 28))
        try await finish(desk.again(7))
        #expect(model.calls.count == 4)
    }

    @Test func anOpenedReviewKeepsItsListWhenANewOneIsRead() async throws
    {
        let first = try record()
        let second = try record(String(repeating: "x", count: 31) + "oooo", today: "2026-12-26")
        let list = Held(Listed.record(first))
        let model = DeskModel()
        let desk = Desk(read: { list.value }, models: { [model.model] })
        try await finish(desk.front())
        #expect(!desk.busy)
        model.held = true
        let review = desk.open(7)
        try await until { model.calls.count == 2 }
        #expect(desk.busy)
        #expect(desk.review(7, at: first) == .asking)
        // The list changes while the review is open and still being asked.
        model.held = false
        list.value = .record(second)
        try await finish(desk.front())
        #expect(model.calls.count == 3)
        #expect(model.calls[2] == Engine.sent(second, ask: .line))
        #expect(desk.busy)
        model.release(1)
        try await finish(review)
        #expect(try answer(desk.review(7, at: first)).from == "model")
        #expect(!desk.busy)
        // Nobody was asked about the new list's week: that takes a tap.
        #expect(model.calls.count == 3)
        #expect(desk.open(7) != nil)
        try await until { model.calls.count == 4 }
        #expect(model.calls[3] == Engine.sent(second, ask: .review, span: 7))
    }

    @Test func aTalkIsBusyUntilItIsAnswered() async throws
    {
        let record = try record(String(repeating: "x", count: 35))
        let model = DeskModel()
        model.held = true
        model.reply = "Floss was ticked."
        let desk = Desk(read: { .record(record) }, models: { [model.model] })
        #expect(desk.front() == nil)
        #expect(!desk.busy)
        let talk = desk.ask("why")
        try await until { model.calls.count == 1 }
        #expect(desk.busy)
        model.release(0)
        try await finish(talk)
        #expect(!desk.busy)
    }

    @Test func reviewWithoutDays() throws
    {
        let record = try record("o")
        var built = 0
        let desk = Desk(read: { .record(record) }, models: { built += 1; return [] })
        #expect(desk.front() == nil)
        #expect(desk.open(7) == nil)
        #expect(desk.open(28) == nil)
        #expect(desk.review(7) == .empty)
        #expect(built == 0)
    }

    @Test func talkWaitsAndSurvivesForget() async throws
    {
        let record = try record(String(repeating: "x", count: 35))
        let model = DeskModel()
        model.held = true
        model.reply = "Floss was ticked."
        let desk = Desk(read: { .record(record) }, models: { [model.model] })
        #expect(desk.front() == nil)
        #expect(desk.ask(" \u{FEFF}\n ") == nil)
        let task = desk.ask("\u{FEFF}  Why? \n")
        #expect(desk.talk == [.yours("Why?")])
        #expect(desk.talking)
        #expect(desk.ask("one more") == nil)
        try await until { model.calls.count == 1 }
        desk.forget()
        model.release(0)
        try await finish(task)
        #expect(!desk.talking)
        try #require(desk.talk.count == 2)
        guard case .back(let back) = desk.talk[1] else {
            Issue.record("Expected a talk answer")
            return
        }
        #expect(back.text == model.reply)
    }

    @Test func talkHistoryOmitsWordlessAnswers() async throws
    {
        let record = try record()
        let model = DeskModel()
        let available = Held(false)
        let desk = Desk(read: { .record(record) }, models: { available.value ? [model.model] : [] })
        try await finish(desk.front())
        try await finish(desk.ask("First"))
        #expect(desk.talk == [.yours("First"), .back(Answer(text: nil, from: nil, by: nil,
            key: "talk:2026-12-25", why: "no key"))])
        available.value = true
        try await finish(desk.ask("Second"))
        try await finish(desk.ask("Third"))
        let said = [Turn(who: .you, text: "First"), Turn(who: .you, text: "Second"), Turn(who: .force, text: model.reply)]
        #expect(model.calls.last == Engine.sent(record, ask: .talk, message: "Third", said: said))
        #expect(model.calls.count == 2)
        #expect(desk.talk.count == 6)
        // Talk answers never fill the line's cache.
        #expect(try answer(desk.line).from == "record")
    }

    @Test func authenticationFailureIsKept() async throws
    {
        let record = try record()
        let model = DeskModel()
        model.failure = ModelError("auth")
        let desk = Desk(read: { .record(record) }, models: { [model.model] })
        try await finish(desk.front())
        #expect(try answer(desk.line).why == "claude: auth")
        #expect(desk.front() == nil)
        #expect(model.calls.count == 1)
    }
}
