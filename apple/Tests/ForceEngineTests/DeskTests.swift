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

    func fail(_ index: Int, _ why: String, server: Bool = false)
    {
        waiting.removeValue(forKey: index)?.resume(throwing: ModelError(why, server: server))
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

    private func answer(_ place: Place?) throws -> Answer
    {
        guard case .words(let answer)? = place else {
            Issue.record("Expected words, got \(String(describing: place))")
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
        #expect(desk.review(7) == nil)
        #expect(desk.again(28) == nil)
        #expect(desk.review(28) == nil)
        #expect(desk.again(nil) == nil)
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
    }

    @Test func noKeyIsNeverTheLastWord() async throws
    {
        let record = try record()
        let model = DeskModel()
        model.held = true
        let models = Held<[EngineModel]>([])
        let desk = Desk(read: { .record(record) }, models: { models.value })
        try await finish(desk.front())
        #expect(try answer(desk.line).why == "no key")
        // The key could not be opened then. It can now, and coming to the front tries again.
        models.value = [model.model]
        let asked = desk.front()
        try await until { model.calls.count == 1 }
        // The words stay until the new answer takes their place.
        #expect(try answer(desk.line).why == "no key")
        model.release(0)
        try await finish(asked)
        #expect(try answer(desk.line).from == "model")
        #expect(desk.front() == nil)
        #expect(model.calls.count == 1)
    }

    @Test func askAgainLeavesAnAnswerInHandForAListThatChangedBack() async throws
    {
        let first = try record()
        let other = try record(String(repeating: "x", count: 31) + "oooo")
        let list = Held(Listed.record(first))
        let model = DeskModel()
        let desk = Desk(read: { list.value }, models: { [model.model] })
        try await finish(desk.front())
        try await finish(desk.open(7))
        #expect(model.calls.count == 2)
        // The list changes, and both asks about it fail.
        list.value = .record(other)
        model.failure = ModelError("down")
        try await finish(desk.front())
        try await finish(desk.open(7))
        #expect(try answer(desk.line).why == "claude: down")
        #expect(try answer(desk.review(7)).why == "claude: down")
        #expect(model.calls.count == 4)
        // It changes back with nobody looking. Ask again stands under the failed answers, not the ones in hand.
        list.value = .record(first)
        #expect(desk.again(nil) == nil)
        #expect(try answer(desk.line).from == "model")
        list.value = .record(other)
        #expect(desk.front() == nil)
        list.value = .record(first)
        #expect(desk.again(7) == nil)
        #expect(try answer(desk.review(7)).from == "model")
        #expect(model.calls.count == 4)
        // Tapped again on the other list, the review shows the answer that failed, and asks nobody.
        list.value = .record(other)
        #expect(desk.open(7) == nil)
        #expect(try answer(desk.review(7)).why == "claude: down")
        // Under that answer, Ask again does ask.
        try await finish(desk.again(7))
        #expect(model.calls.count == 5)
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
        // Changed settings close a review. It takes a tap to pay for it again.
        desk.forget()
        #expect(desk.review(7) == nil)
        #expect(desk.review(28) == nil)
        try await finish(desk.open(28))
        #expect(model.calls.count == 5)
        #expect(desk.review(7) == nil)
    }

    @Test func aTapThatFindsNoListOpensNoReview() async throws
    {
        let record = try record(String(repeating: "x", count: 35))
        let list = Held(Listed.record(record))
        let model = DeskModel()
        model.reply = "Floss was ticked."
        let desk = Desk(read: { list.value }, models: { [model.model] })
        #expect(desk.review(7) == nil)
        try await finish(desk.open(7))
        #expect(try answer(desk.review(7)).text == model.reply)
        for missing in [Listed.noList, .unreadable] {
            list.value = missing
            #expect(desk.again(7) == nil)
            #expect(desk.review(7) == nil)
            #expect(desk.open(28) == nil)
            #expect(desk.review(28) == nil)
            #expect(desk.listed == missing)
        }
        #expect(model.calls.count == 1)
    }

    @Test func everyTapReadsTheListFirst() async throws
    {
        let quiet = try record(String(repeating: "x", count: 35))
        let earned = try record()
        let list = Held(Listed.record(quiet))
        let model = DeskModel()
        model.reply = "Floss was ticked."
        let desk = Desk(read: { list.value }, models: { [model.model] })
        #expect(desk.front() == nil)
        // The list changed behind the app, and nobody has looked since.
        list.value = .record(earned)
        try await finish(desk.open(7))
        #expect(desk.listed == .record(earned))
        // The review is asked for. The line is not: Today is not the screen in front.
        #expect(model.calls == [Engine.sent(earned, ask: .review, span: 7)])
        list.value = .record(quiet)
        try await finish(desk.again(7))
        #expect(model.calls.last == Engine.sent(quiet, ask: .review, span: 7))
        #expect(model.calls.count == 2)
        // Nothing is earned on the list as it is now, so Ask again asks nobody.
        #expect(desk.again(nil) == nil)
        #expect(desk.line == .empty)
        #expect(model.calls.count == 2)
    }

    @Test func aTalkIsAboutTheListReadWhenItWasSent() async throws
    {
        let quiet = try record(String(repeating: "x", count: 35))
        let earned = try record()
        let list = Held(Listed.record(quiet))
        let model = DeskModel()
        let desk = Desk(read: { list.value }, models: { [model.model] })
        #expect(desk.front() == nil)
        list.value = .record(earned)
        try await finish(desk.ask("why?"))
        try await until { !desk.busy }
        #expect(desk.talk.first == .yours("why?"))
        #expect(model.calls.contains(try #require(Engine.sent(earned, ask: .talk, message: "why?"))))
        // Today is in front, so the list that was found gets its line too.
        #expect(try answer(desk.line).text == model.reply)
        // With no list to read, nothing is sent, and the box keeps the words.
        list.value = .unreadable
        let calls = model.calls.count
        #expect(desk.ask("and now?") == nil)
        #expect(desk.listed == .unreadable)
        #expect(desk.talk.count == 2)
        #expect(!desk.talking)
        #expect(model.calls.count == calls)
    }

    private func gpt(_ asked: Held<[String]>) -> EngineModel
    {
        EngineModel(name: "gpt") { _, _ in
            await MainActor.run { asked.value.append("gpt") }
            return "Floss was left open on Wednesday and Thursday."
        }
    }

    @Test func aModelThatFailsAfterTheAppLeftIsTheLastOneAsked() async throws
    {
        let record = try record()
        let first = DeskModel()
        first.held = true
        let asked = Held<[String]>([])
        let second = gpt(asked)
        let desk = Desk(read: { .record(record) }, models: { [first.model, second] })
        let task = desk.front()
        try await until { first.calls.count == 1 }
        desk.away()
        first.fail(0, "down")
        try await finish(task)
        let line = try answer(desk.line)
        #expect(line.from == "record")
        #expect(line.why == "claude: down")
        #expect(asked.value.isEmpty)
        // The next ask is its own. Back in front, a model that is down hands over to the next.
        first.held = false
        first.failure = ModelError("down")
        try await finish(desk.again(nil))
        #expect(asked.value == ["gpt"])
        #expect(try answer(desk.line).by == "gpt")
    }

    @Test func anAnswerThatLandsAfterTheAppLeftIsKept() async throws
    {
        let record = try record()
        let first = DeskModel()
        first.held = true
        let asked = Held<[String]>([])
        let second = gpt(asked)
        let desk = Desk(read: { .record(record) }, models: { [first.model, second] })
        let task = desk.front()
        try await until { first.calls.count == 1 }
        desk.away()
        first.release(0)
        try await finish(task)
        #expect(try answer(desk.line).by == "claude")
        #expect(asked.value.isEmpty)
    }

    @Test func aTalkLeftBehindAsksNobodyElseEither() async throws
    {
        let record = try record(String(repeating: "x", count: 35))
        let first = DeskModel()
        first.held = true
        let asked = Held<[String]>([])
        let second = gpt(asked)
        let desk = Desk(read: { .record(record) }, models: { [first.model, second] })
        #expect(desk.front() == nil)
        let task = desk.ask("why?")
        try await until { first.calls.count == 1 }
        desk.away()
        first.fail(0, "timeout")
        try await finish(task)
        #expect(asked.value.isEmpty)
        #expect(desk.talk.last == .back(Answer(text: nil, from: nil, by: nil, key: "talk:2026-12-25", why: "claude: timeout")))
        #expect(!desk.talking)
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
        #expect(desk.review(7) == .asking)
        // The list changes while the review is open and still being asked.
        model.held = false
        list.value = .record(second)
        try await finish(desk.front())
        #expect(model.calls.count == 3)
        #expect(model.calls[2] == Engine.sent(second, ask: .line))
        #expect(desk.busy)
        model.release(1)
        try await finish(review)
        #expect(try answer(desk.review(7)).from == "model")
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
        // "No key" was never the last word. The key opens now, so the tap that sent the words gets Today its line too.
        try await until {
            if case .words(let line) = desk.line {
                return line.from == "model"
            }
            return false
        }
        #expect(model.calls.count == 2)
        try await finish(desk.ask("Third"))
        let said = [Turn(who: .you, text: "First"), Turn(who: .you, text: "Second"), Turn(who: .force, text: model.reply)]
        #expect(model.calls.last == Engine.sent(record, ask: .talk, message: "Third", said: said))
        #expect(model.calls.count == 3)
        #expect(desk.talk.count == 6)
        // Talk answers never fill the line's cache: the line was asked for once, with its own message.
        let line = try #require(Engine.sent(record, ask: .line))
        #expect(model.calls.filter { $0 == line }.count == 1)
        #expect(try answer(desk.line).key != "talk:2026-12-25")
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

    @Test func paidDropsOnlyTheLineWhoseReasonIsExactlyServerPay() async throws
    {
        let record = try record()
        for why in ["pay", "day", "down"] {
            let model = DeskModel()
            model.failure = ModelError(why, server: true)
            let desk = Desk(read: { .record(record) }, models: { [model.model] })
            try await finish(desk.front())
            try await finish(desk.open(7))
            try await finish(desk.ask("Why?"))
            let review = desk.review(7)
            let talk = desk.talk
            model.failure = nil
            let task = desk.paid()
            if why == "pay" {
                try await finish(task)
                #expect(try answer(desk.line).from == "model")
                #expect(model.calls.count == 4)
            } else {
                #expect(task == nil)
                #expect(try answer(desk.line).why == "server: \(why)")
                #expect(model.calls.count == 3)
            }
            #expect(desk.review(7) == review)
            #expect(desk.talk == talk)
        }
    }

    @Test func paidKeepsAMixedReasonAndOtherAnswers() async throws
    {
        let record = try record()
        let first = EngineModel(name: "claude") { _, _ in throw ModelError("timeout") }
        let second = EngineModel(name: "gpt") { _, _ in throw ModelError("pay", server: true) }
        let desk = Desk(read: { .record(record) }, models: { [first, second] })
        try await finish(desk.front())
        #expect(try answer(desk.line).why == "claude: timeout, server: pay")
        #expect(desk.paid() == nil)
    }

    // What the server answers next: a status, or the words.
    private func viaServer(_ reply: Held<Reply>) throws -> [EngineModel]
    {
        let server = Server("https://force.example", fetch: { _ in await reply.value })
        return try #require(server).models("made-up-token")
    }

    @Test func theServersNoIsKnownUntilItAnswersAgain() async throws
    {
        let record = try record()
        let words = try JSONSerialization.data(withJSONObject: ["text": "Floss was left open on Wednesday and Thursday."])
        let reply = Held(Reply(status: 401, body: Data()))
        let models = try viaServer(reply)
        let desk = Desk(read: { .record(record) }, models: { models })
        #expect(!desk.signedOut)
        try await finish(desk.front())
        #expect(try answer(desk.line).why == "server: out")
        #expect(desk.signedOut)
        // Not getting through says nothing about the sign-in.
        reply.value = Reply(status: 500, body: Data())
        try await finish(desk.again(nil))
        #expect(try answer(desk.line).why == "server: down")
        #expect(desk.signedOut)
        reply.value = Reply(status: 200, body: words)
        try await finish(desk.again(nil))
        #expect(try answer(desk.line).from == "model")
        #expect(!desk.signedOut)
        // A talk hears it as well, and signing in again forgets it, though the talk still stands.
        reply.value = Reply(status: 401, body: Data())
        try await finish(desk.ask("Why?"))
        #expect(desk.signedOut)
        // A key or a model's name is not the sign-in.
        desk.forget()
        #expect(desk.signedOut)
        desk.forget(account: true)
        #expect(!desk.signedOut)
        #expect(desk.talk.count == 2)
    }

    @Test func wordsThatFailTheCheckStillSayTheServerLetThisPhoneIn() async throws
    {
        let record = try record()
        let reply = Held(Reply(status: 401, body: Data()))
        let models = try viaServer(reply)
        let desk = Desk(read: { .record(record) }, models: { models })
        try await finish(desk.front())
        #expect(desk.signedOut)
        reply.value = Reply(status: 200, body: try JSONSerialization.data(withJSONObject: ["text": "Floss was ticked 99 times."]))
        try await finish(desk.again(nil))
        #expect(try answer(desk.line).why == "claude: check number")
        #expect(!desk.signedOut)
    }

    @Test func anAnswerWithAKeyOfOnesOwnSaysNothingOfTheSignIn() async throws
    {
        let record = try record()
        let models = Held(try viaServer(Held(Reply(status: 401, body: Data()))))
        let desk = Desk(read: { .record(record) }, models: { models.value })
        try await finish(desk.front())
        #expect(desk.signedOut)
        models.value = [EngineModel(name: "claude") { _, _ in "Floss was left open on Wednesday and Thursday." }]
        desk.forget()
        try await finish(desk.front())
        #expect(try answer(desk.line).from == "model")
        #expect(desk.signedOut)
        try await finish(desk.ask("Why?"))
        #expect(desk.talk.count == 2)
        #expect(desk.signedOut)
    }

    @Test func aNoFromBeforeSigningInAgainIsNotAboutThisSignIn() async throws
    {
        let record = try record()
        let model = DeskModel()
        model.held = true
        let desk = Desk(read: { .record(record) }, models: { [model.model] })
        let line = desk.front()
        let talk = desk.ask("Why?")
        try await until { model.calls.count == 2 }
        desk.forget(account: true)
        model.fail(0, "out", server: true)
        model.fail(1, "out", server: true)
        try await finish(line)
        try await finish(talk)
        #expect(!desk.signedOut)
        #expect(!desk.busy)
    }

    @Test func anAskFromBeforeASettingsChangeIsNotSentAfterIt() async throws
    {
        let record = try record()
        let model = DeskModel()
        let desk = Desk(read: { .record(record) }, models: { [model.model] })
        let old = desk.front()
        desk.forget()
        try await finish(old)
        #expect(model.calls.isEmpty)
        #expect(!desk.busy)
        try await finish(desk.front())
        #expect(model.calls.count == 1)
        #expect(try answer(desk.line).from == "model")
    }

    // A failed check is tried again, and a model that is down hands over. Neither for an ask from before the change.
    @Test(arguments: [nil, "down"], [false, true])
    func aSettingsChangeDuringAnAskStopsTheSecondTryAndTheNextModel(_ why: String?, _ talks: Bool) async throws
    {
        let list = Held(try record(String(repeating: "x", count: 35)))
        let asked = Held<[String]>([])
        let change = Held(false)
        let desk = Held<Desk?>(nil)
        let models = ["claude", "gpt"].map { name in
            EngineModel(name: name) { _, _ in
                try await MainActor.run {
                    asked.value.append(name)
                    if change.value {
                        desk.value?.forget()
                    }
                    if let why {
                        throw ModelError(why)
                    }
                    return "Floss was ticked 99 times."
                }
            }
        }
        let open = Desk(read: { .record(list.value) }, models: { models })
        desk.value = open
        #expect(open.front() == nil)
        if !talks {
            list.value = try record()
        }
        try await finish(talks ? open.ask("Why?") : open.front())
        #expect(asked.value.count > 1)
        asked.value = []
        open.forget()
        change.value = true
        try await finish(talks ? open.ask("Why?") : open.front())
        #expect(asked.value == ["claude"])
        #expect(!open.busy)
    }
}
