@testable import ForceEngine
import Foundation
import Testing

private actor FakeModel
{
    struct Call: Sendable
    {
        let system: String, user: String
    }
    private let name: String
    private var replies: [Result<String, any Error>]
    private(set) var calls: [Call] = []

    init(_ name: String, _ replies: [Result<String, any Error>])
    {
        self.name = name
        self.replies = replies
    }

    init(_ replies: [Result<String, any Error>])
    {
        self.name = "claude"
        self.replies = replies
    }

    nonisolated var model: EngineModel {
        EngineModel(name: name) { system, user in try await self.ask(system, user) }
    }

    private func ask(_ system: String, _ user: String) throws -> String
    {
        calls.append(Call(system: system, user: user))
        guard !replies.isEmpty else {
            throw ModelError("unexpected call")
        }
        return try replies.removeFirst().get()
    }
}

struct EngineTests
{
    private let today = "2026-12-25"
    private let words = "Floss was left open on Wednesday and Thursday."

    private func habit(_ id: String = "a", _ name: String = "Floss", _ marks: String = String(repeating: "x", count: 32) + "ooo",
                       since: String? = nil, ended: String? = nil) -> EngineHabit
    {
        EngineHabit(id: id, name: name, marks: marks, since: since, ended: ended)
    }

    private var record: EngineRecord { EngineRecord(today: today, habits: [habit()]) }
    private var quiet: EngineRecord { EngineRecord(today: today, habits: [habit("a", "Floss", String(repeating: "x", count: 35))]) }

    private func fake(_ replies: String...) -> FakeModel
    {
        FakeModel(replies.map { .success($0) })
    }

    @Test func lineSilence() async
    {
        let f = fake("unused")
        #expect(await Engine.line(quiet, models: [f.model]) == Answer(text: nil, from: nil, by: nil, key: nil, why: "nothing"))
        #expect(await f.calls.isEmpty)
    }

    @Test func lineFactsAndWords() async throws
    {
        let f = fake(words)
        #expect(await Engine.line(record, models: [f.model]) == Answer(text: words, from: "model", by: "claude", key: "two:a:2026-12-25", why: nil))
        let calls = await f.calls
        #expect(calls.count == 1)
        let first = try #require(calls.first)
        #expect(first.system == Prompt.rules)
        #expect(first.user.contains(Findings.lineFacts(record, try #require(Findings.pick(record)))))
    }

    @Test func trimsReply() async
    {
        #expect(await Engine.line(record, models: [fake("  " + words + "  ").model]).text == words)
    }

    @Test func retriesCheckOnce() async throws
    {
        let f = fake("Floss was left open on Monday.", words)
        let answer = await Engine.line(record, models: [f.model])
        let calls = await f.calls
        try #require(calls.count == 2)
        #expect(calls[1].user.hasPrefix(calls[0].user))
        #expect(calls[1].user.contains("Floss was left open on Monday."))
        #expect(calls[1].user.contains("Write it again"))
        #expect(answer.text == words)
        #expect(answer.from == "model")
    }

    @Test func secondFailedCheckStops() async throws
    {
        let f = fake("Floss was left open on Monday.", "Floss was left open on 99 December.")
        let g = FakeModel("gpt", [.success("unused")])
        let answer = await Engine.line(record, models: [f.model, g.model])
        #expect(answer.text == Fallback.line(record, try #require(Findings.pick(record))))
        #expect(answer.from == "record")
        #expect(answer.by == nil)
        #expect(answer.why == "claude: check number")
        #expect(await f.calls.count == 2)
        #expect(await g.calls.isEmpty)
    }

    @Test func nextModelAfterFailure() async
    {
        let f = FakeModel([.failure(ModelError("limit"))])
        let g = FakeModel("gpt", [.success(words)])
        let answer = await Engine.line(record, models: [f.model, g.model])
        #expect(answer.from == "model")
        #expect(answer.by == "gpt")
        #expect(answer.why == nil)
    }

    @Test func anAskThatWasCalledOffAsksNobodyElse() async
    {
        let first = EngineModel(name: "claude") { _, _ in
            withUnsafeCurrentTask { $0?.cancel() }
            throw ModelError("timeout")
        }
        let next = FakeModel("gpt", [.success(words)])
        let record = record
        // Its own task, so that calling it off stops this ask and not the test.
        let answer = await Task { await Engine.line(record, models: [first, next.model]) }.value
        #expect(answer.from == "record")
        #expect(answer.why == "claude: timeout")
        #expect(await next.calls.isEmpty)
    }

    @Test func providerFailuresArePrivate() async
    {
        let f = FakeModel([.failure(ModelError("auth"))])
        let g = FakeModel("gpt", [.failure(ModelError("limit"))])
        #expect(await Engine.line(record, models: [f.model, g.model]).why == "claude: auth, gpt: limit")
        let secret = "made-up-secret"
        let bad = FakeModel([.failure(NSError(domain: secret, code: 1))])
        let answer = await Engine.line(record, models: [bad.model])
        #expect(answer.why == "claude: bad")
        #expect(!String(describing: answer).contains(secret))
    }

    @Test func unknownReasonIsBad() async
    {
        #expect(await Engine.line(record, models: [FakeModel([.failure(ModelError("mystery"))]).model]).why == "claude: bad")
    }

    @Test func lineWithoutModels() async
    {
        let answer = await Engine.line(record, models: [])
        #expect(answer.from == "record")
        #expect(answer.why == "no key")
    }

    @Test func reviewSilence() async
    {
        let one = EngineRecord(today: today, habits: [habit("a", "Floss", "o")])
        let f = fake("unused")
        #expect(await Engine.review(one, span: 7, models: [f.model]) == Answer(text: nil, from: nil, by: nil, key: "review:7:2026-12-25", why: "nothing"))
        #expect(await f.calls.isEmpty)
    }

    @Test func reviewFactsAndWords() async throws
    {
        let f = fake(words)
        let answer = await Engine.review(record, span: 28, models: [f.model])
        #expect(answer.from == "model")
        #expect(answer.key == "review:28:2026-12-25")
        let first = try #require(await f.calls.first)
        #expect(first.user.contains(try #require(Findings.reviewFacts(record, span: 28))))
    }

    @Test func reviewFallback() async
    {
        let f = fake("Floss was open on Monday.", "Floss was open on Tuesday.")
        let answer = await Engine.review(record, span: 7, models: [f.model])
        #expect(answer.text == Fallback.review(record, span: 7))
        #expect(answer.from == "record")
    }

    @Test func numberInName() async
    {
        let named = EngineRecord(today: today, habits: [habit("b", "Read 20 pages")])
        #expect(await Engine.review(named, span: 28, models: [fake("Read 20 pages was left open on Wednesday and Thursday.").model]).from == "model")
    }

    @Test func namesLendNoNumbersOrDays() async
    {
        let named = EngineRecord(today: today, habits: [habit("a", "Monday yoga"), habit("b", "Read 20 pages", String(repeating: "x", count: 35))])
        let invented = "Monday yoga was left open on Monday, 20 times."
        let answer = await Engine.review(named, span: 7, models: [fake(invented, invented).model])
        #expect(answer.from == "record")
        #expect(answer.why == "claude: check number")
        let whole = fake("Monday yoga was left open on Wednesday and Thursday. Read 20 pages was ticked on all 7 days.")
        #expect(await Engine.review(named, span: 7, models: [whole.model]).from == "model")
    }

    @Test func changedDays() async throws
    {
        let changed = EngineRecord(today: today, habits: [habit("a", "Gym", String(repeating: "x", count: 27) + "x--x-xoo", since: "2026-12-23")])
        let facts = try #require(Findings.reviewFacts(changed, span: 7))
        #expect(facts.contains("Gym, since its days were changed on Wednesday 23 December: on the list 2 days, ticked 1, left open 1: Thursday 24 December (yesterday)."))
        let before = fake("Gym was ticked on Monday 21 December.", "Gym was ticked on Monday 21 December.")
        #expect(await Engine.review(changed, span: 7, models: [before.model]).why == "claude: check number")
        let since = fake("Since Wednesday 23 December Gym was ticked 1 day and left open on Thursday.")
        #expect(await Engine.review(changed, span: 7, models: [since.model]).from == "model")
        #expect(try #require(await since.calls.first).user.contains(facts))
    }

    @Test func takenOffList() async throws
    {
        let gone = EngineRecord(today: today, habits: [habit("a", "Gym", String(repeating: "x", count: 34) + "o"),
            habit("b", "Floss", String(repeating: "x", count: 27) + "xxoxo---", ended: "2026-12-23"), habit("c", "Read", ended: today)])
        let facts = try #require(Findings.reviewFacts(gone, span: 7))
        #expect(facts.contains("Floss, taken off the list on Wednesday 23 December: on the list 5 days, ticked 3, left open 2: Sunday 20 December and Tuesday 22 December."))
        #expect(facts.contains("Read, taken off the list today: on the list 7 days, ticked 5, left open 2: "))
        let said = fake("Floss was ticked on 3 of its 5 days before it came off the list on Wednesday 23 December.")
        #expect(await Engine.review(gone, span: 7, models: [said.model]).from == "model")
        #expect(try #require(await said.calls.first).user.contains(facts))
        let unused = fake("unused")
        #expect(await Engine.line(gone, models: [unused.model]).why == "nothing")
        #expect(await unused.calls.isEmpty)
        #expect(Findings.talkFacts(gone).hasSuffix("\nToday so far: Gym open."))
        #expect(Prompt.rules.contains("taken off the list"))
    }

    @Test func absentNamesLendNothing() async
    {
        let old = EngineRecord(today: today, habits: [habit("a", "Gym", String(repeating: "x", count: 32) + "oxo"),
            habit("b", "Monday", String(repeating: "x", count: 10) + String(repeating: "-", count: 25), ended: "2026-12-01")])
        let reply = "Gym was left open on Monday."
        #expect(await Engine.review(old, span: 7, models: [fake(reply, reply).model]).why == "claude: check day")
        #expect(await Engine.review(old, span: 28, models: [fake("Monday was ticked on all 4 of its days.").model]).from == "model")
        let current = EngineRecord(today: today, habits: [habit("a", "Gym", String(repeating: "x", count: 34) + "o"),
            habit("b", "Monday", String(repeating: "-", count: 34) + "o")])
        #expect(await Engine.talk(current, message: "what is left?", said: [], models: [fake("Monday is open today.").model]).from == "model")
    }

    @Test func talkTimeFromPerson() async
    {
        let named = EngineRecord(today: today, habits: [habit("a", "Morning run")])
        let words = "Morning run was left open on Wednesday and Thursday, both in the morning."
        let refused = await Engine.talk(named, message: "why is Morning run open", said: [], models: [fake(words, words).model])
        #expect(refused.text == nil)
        #expect(refused.why == "claude: check day")
        #expect(await Engine.talk(named, message: "I run in the morning, why is Morning run open", said: [], models: [fake(words).model]).from == "model")
    }

    @Test func talkSilence() async
    {
        let f = fake("unused")
        #expect(await Engine.talk(record, message: "   ", said: [], models: [f.model]) == Answer(text: nil, from: nil, by: nil, key: "talk:2026-12-25", why: "nothing"))
        #expect(await f.calls.isEmpty)
    }

    @Test func talkWithoutModels() async
    {
        #expect(await Engine.talk(record, message: "why", said: [], models: []) == Answer(text: nil, from: nil, by: nil, key: "talk:2026-12-25", why: "no key"))
    }

    @Test func talkOwnNumbersAndDays() async
    {
        let words = "You wrote 40 minutes on Monday. Floss was open on Wednesday and Thursday."
        let answer = await Engine.talk(record, message: "I did 40 minutes on Monday, why is Floss open", said: [], models: [fake(words).model])
        #expect(answer.text == words)
        #expect(answer.from == "model")
    }

    @Test func earlierPersonMessagesOnly() async
    {
        let you = fake("You wrote 40 minutes. Floss was open on Wednesday and Thursday.")
        #expect(await Engine.talk(record, message: "why is Floss open", said: [Turn(who: .you, text: "I did 40 minutes.")], models: [you.model]).from == "model")
        let force = fake("You did 40 minutes. Floss was open on Wednesday and Thursday.", "Floss was open on Wednesday and Thursday.")
        #expect(await Engine.talk(record, message: "why is Floss open", said: [Turn(who: .force, text: "You did 40 minutes.")], models: [force.model]).from == "model")
        #expect(await force.calls.count == 2)
    }

    @Test func aLongTalkLeavesOutItsOldestWords() async throws
    {
        let words = "You wrote 40 minutes. Floss was open on Wednesday and Thursday."
        var said = [Turn(who: .you, text: "I did 40 minutes."), Turn(who: .force, text: "Noted."),
            Turn(who: .you, text: String(repeating: "x", count: 15000))]
        #expect(await Engine.talk(record, message: "why", said: said, models: [fake(words).model]).from == "model")
        said[2] = Turn(who: .you, text: String(repeating: "x", count: 16000))
        let left = fake(words, words)
        #expect(await Engine.talk(record, message: "why", said: said, models: [left.model]).why == "claude: check number")
        let user = try #require(await left.calls.first).user
        #expect(user == Prompt.talkAsk(facts: Findings.talkFacts(record), said: [], message: "why"))
        #expect(Engine.sent(record, ask: .talk, message: "why", said: said) == user)
    }

    @Test func inventedNumberFailsTwice() async
    {
        let words = "You did 40 minutes. Floss was open on Wednesday and Thursday."
        let answer = await Engine.talk(record, message: "why is Floss open", said: [], models: [fake(words, words).model])
        #expect(answer.text == nil)
        #expect(answer.from == nil)
        #expect(answer.why == "claude: check number")
    }

    @Test func talkIsOneMessage() async throws
    {
        let f = fake("Floss was open on Wednesday and Thursday.")
        _ = await Engine.talk(record, message: "why is Floss open", said: [Turn(who: .you, text: "I did 40 minutes."), Turn(who: .force, text: "Noted.")], models: [f.model])
        let user = try #require(await f.calls.first).user
        #expect(user.contains("I did 40 minutes."))
        #expect(user.contains("Noted."))
        #expect(user.contains("why is Floss open"))
    }

    @Test func adviceOnlyInTalk() async
    {
        let advice = "Floss was open on Wednesday and Thursday. You should tie it to brushing."
        #expect(await Engine.talk(record, message: "what can I try", said: [], models: [fake(advice).model]).from == "model")
        #expect(await Engine.line(record, models: [fake(advice, advice).model]).from == "record")
    }

    @Test func sentMessages() throws
    {
        let finding = try #require(Findings.pick(record))
        #expect(Engine.sent(record, ask: .line) == Prompt.lineAsk(finding, facts: Findings.lineFacts(record, finding)))
        #expect(Engine.sent(quiet, ask: .line) == nil)
        #expect(Engine.sent(record, ask: .review) == Prompt.reviewAsk(facts: try #require(Findings.reviewFacts(record, span: 7))))
        #expect(Engine.sent(record, ask: .talk, message: "why") == Prompt.talkAsk(facts: Findings.talkFacts(record), said: [], message: "why"))
        #expect(Engine.sent(record, ask: .talk, message: " ") == nil)
    }

    @Test func failureOnRetryContinues() async
    {
        let f = FakeModel([.success("Floss on Monday."), .failure(ModelError("timeout"))])
        let g = FakeModel("gpt", [.success(words)])
        #expect(await Engine.line(record, models: [f.model, g.model]).by == "gpt")
        #expect(await f.calls.count == 2)
        #expect(await g.calls.count == 1)
    }
}
