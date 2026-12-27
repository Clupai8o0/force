public struct Answer: Equatable, Sendable
{
    public let text: String?
    public let from: String?
    public let by: String?
    public let key: String?
    public let why: String?

    public init(text: String?, from: String?, by: String?, key: String?, why: String?)
    {
        self.text = text
        self.from = from
        self.by = by
        self.key = key
        self.why = why
    }
}

public enum Engine: Sendable
{
    private struct Said
    {
        let text: String?, by: String?, why: String?
    }

    static let wrongs = ["auth", "pay", "limit", "down", "bad", "timeout", "refused", "cut", "empty"]

    private static func say(_ ask: Ask, _ user: String, _ facts: String, _ names: [String], _ models: [EngineModel]) async -> Said
    {
        var notes: [String] = []
        for model in models {
            do {
                var reply = try await model.ask(Prompt.rules, user)
                var result = Check.check(ask, reply, facts: facts, names: names)
                if !result.ok {
                    reply = try await model.ask(Prompt.rules, Prompt.again(user: user, reply: reply, result: result))
                    result = Check.check(ask, reply, facts: facts, names: names)
                }
                if result.ok {
                    return Said(text: EngineText.trim(reply), by: model.name, why: nil)
                }
                notes.append("\(model.name): check \(result.why ?? "undefined")")
                break
            } catch {
                if let error = error as? ModelError, error.server {
                    let words = ["out", "day", "pay", "down", "timeout", "bad"]
                    notes.append("server: \(words.contains(error.why) ? error.why : "bad")")
                    break
                }
                let why = (error as? ModelError)?.why ?? "bad"
                notes.append("\(model.name): \(wrongs.contains(why) ? why : "bad")")
                // Called off: nobody else is asked, and the why names only the models that were.
                if Task.isCancelled {
                    break
                }
            }
        }
        return Said(text: nil, by: nil, why: notes.isEmpty ? "no key" : notes.joined(separator: ", "))
    }

    private static func answer(_ said: Said, _ key: String, _ fallback: String?) -> Answer
    {
        if let text = said.text {
            return Answer(text: text, from: "model", by: said.by, key: key, why: nil)
        }
        return Answer(text: fallback, from: fallback == nil ? nil : "record", by: nil, key: key, why: said.why)
    }

    private static func nothing(_ key: String?) -> Answer
    {
        Answer(text: nil, from: nil, by: nil, key: key, why: "nothing")
    }

    public static func line(_ record: EngineRecord, models: [EngineModel]) async -> Answer
    {
        guard let finding = Findings.pick(record) else {
            return nothing(nil)
        }
        let facts = Findings.lineFacts(record, finding)
        let said = await say(.line, Prompt.lineAsk(finding, facts: facts), facts, [finding.name], models)
        return answer(said, finding.key, Fallback.line(record, finding))
    }

    public static func review(_ record: EngineRecord, span: Int, models: [EngineModel]) async -> Answer
    {
        let key = "review:\(span):\(record.today)"
        guard let facts = Findings.reviewFacts(record, span: span) else {
            return nothing(key)
        }
        let said = await say(.review, Prompt.reviewAsk(facts: facts), facts, Findings.reviewNames(record, span: span), models)
        return answer(said, key, Fallback.review(record, span: span))
    }

    public static func talk(_ record: EngineRecord, message: String, said: [Turn], models: [EngineModel]) async -> Answer
    {
        let key = "talk:\(record.today)"
        if EngineText.trim(message).isEmpty {
            return nothing(key)
        }
        let facts = Findings.talkFacts(record)
        let kept = Prompt.recent(facts: facts, said: said, message: message)
        // Only the person's own numbers and days count as extra facts.
        let theirs = kept.filter { $0.who == .you }.map(\.text) + [message]
        let reply = await say(.talk, Prompt.talkAsk(facts: facts, said: kept, message: message),
            ([facts] + theirs).joined(separator: "\n"), Findings.talkNames(record), models)
        return answer(reply, key, nil)
    }

    public static func sent(_ record: EngineRecord, ask: Ask, span: Int = 7, message: String = "", said: [Turn] = []) -> String?
    {
        switch ask {
        case .line:
            return Findings.pick(record).map { Prompt.lineAsk($0, facts: Findings.lineFacts(record, $0)) }
        case .review:
            return Findings.reviewFacts(record, span: span).map { Prompt.reviewAsk(facts: $0) }
        case .talk:
            if EngineText.trim(message).isEmpty {
                return nil
            }
            let facts = Findings.talkFacts(record)
            return Prompt.talkAsk(facts: facts, said: Prompt.recent(facts: facts, said: said, message: message), message: message)
        }
    }
}
