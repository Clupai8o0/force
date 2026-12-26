import Observation

public enum Listed: Equatable, Sendable
{
    case record(EngineRecord), noList, unreadable
}

/// What stands where an answer goes.
public enum Place: Equatable, Sendable
{
    case empty, asking, words(Answer)
}

/// One thing in the talk.
public enum Entry: Equatable, Sendable
{
    case yours(String), back(Answer)
}

@MainActor @Observable
public final class Desk
{
    public private(set) var listed: Listed?
    public private(set) var talk: [Entry] = []
    public private(set) var talking = false

    private var answers: [String: Answer] = [:]
    private var asking: Set<String> = []
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let read: @MainActor () -> Listed
    @ObservationIgnored private let models: @MainActor () -> [EngineModel]

    public init(read: @escaping @MainActor () -> Listed, models: @escaping @MainActor () -> [EngineModel])
    {
        self.read = read
        self.models = models
    }

    public var line: Place {
        place(nil)
    }

    public func review(_ span: Int) -> Place
    {
        place(span)
    }

    /// The review that was opened. A read can land while it is open, and must not leave it asking for good.
    public func review(_ span: Int, at record: EngineRecord) -> Place
    {
        guard let sent = Engine.sent(record, ask: .review, span: span) else {
            return .empty
        }
        if let answer = answers[sent] {
            return .words(answer)
        }
        return .asking
    }

    /// Whether a model is being asked right now.
    public var busy: Bool {
        talking || !asking.isEmpty
    }

    private func message(_ span: Int?) -> String?
    {
        guard case .record(let record) = listed else {
            return nil
        }
        return Engine.sent(record, ask: span == nil ? .line : .review, span: span ?? 7)
    }

    private func place(_ span: Int?) -> Place
    {
        guard let sent = message(span) else {
            return .empty
        }
        if let answer = answers[sent] {
            return .words(answer)
        }
        return .asking
    }

    private func want(_ span: Int?) -> Task<Void, Never>?
    {
        guard case .record(let record) = listed, let sent = message(span),
              answers[sent] == nil, !asking.contains(sent) else {
            return nil
        }
        asking.insert(sent)
        let call = generation
        let models = models()
        return Task {
            let answer: Answer
            if let span {
                answer = await Engine.review(record, span: span, models: models)
            } else {
                answer = await Engine.line(record, models: models)
            }
            // An old ask must not remove a new ask for the same message.
            guard call == generation else {
                return
            }
            asking.remove(sent)
            answers[sent] = answer
        }
    }

    @discardableResult public func front() -> Task<Void, Never>?
    {
        listed = read()
        return want(nil)
    }

    @discardableResult public func open(_ span: Int) -> Task<Void, Never>?
    {
        want(span)
    }

    @discardableResult public func again(_ span: Int?) -> Task<Void, Never>?
    {
        if let sent = message(span) {
            answers.removeValue(forKey: sent)
        }
        return want(span)
    }

    @discardableResult public func ask(_ words: String) -> Task<Void, Never>?
    {
        let words = EngineText.trim(words)
        guard !words.isEmpty, !talking, case .record(let record) = listed else {
            return nil
        }
        let said = talk.compactMap { entry -> Turn? in
            switch entry {
            case .yours(let text):
                return Turn(who: .you, text: text)
            case .back(let answer):
                return answer.text.map { Turn(who: .force, text: $0) }
            }
        }
        talk.append(.yours(words))
        talking = true
        let models = models()
        return Task {
            let answer = await Engine.talk(record, message: words, said: said, models: models)
            talk.append(.back(answer))
            talking = false
        }
    }

    public func forget()
    {
        generation += 1
        answers.removeAll()
        asking.removeAll()
    }
}
