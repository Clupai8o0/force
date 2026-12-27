import Foundation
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
    /// The server's last word was that nobody is signed in. Only for as long as this is open (D49).
    public private(set) var signedOut = false

    private var answers: [String: Answer] = [:]
    private var asking: Set<String> = []
    // The list each open review is about, by its span.
    private var reviews: [Int: EngineRecord] = [:]
    @ObservationIgnored private var generation = 0
    // How many times the app has left the front.
    @ObservationIgnored private var aways = 0
    @ObservationIgnored private let read: @MainActor () -> Listed
    @ObservationIgnored private let models: @MainActor () -> [EngineModel]

    public init(read: @escaping @MainActor () -> Listed, models: @escaping @MainActor () -> [EngineModel])
    {
        self.read = read
        self.models = models
    }

    public var line: Place {
        guard case .record(let record) = listed else {
            return .empty
        }
        return place(message(record, nil))
    }

    /// The review that was tapped, about the list read at that tap. A list read later does not change it.
    /// Nil when there is none: nothing was tapped, or there was no list to review.
    public func review(_ span: Int) -> Place?
    {
        reviews[span].map { place(message($0, span)) }
    }

    /// The talk so far, as a model is given it again with the next words.
    public var said: [Turn] {
        talk.compactMap { entry -> Turn? in
            switch entry {
            case .yours(let text):
                return Turn(who: .you, text: text)
            case .back(let answer):
                return answer.text.map { Turn(who: .force, text: $0) }
            }
        }
    }

    /// Whether a model is being asked right now.
    public var busy: Bool {
        talking || !asking.isEmpty
    }

    private func message(_ record: EngineRecord, _ span: Int?) -> String?
    {
        Engine.sent(record, ask: span == nil ? .line : .review, span: span ?? 7)
    }

    private func place(_ sent: String?) -> Place
    {
        guard let sent else {
            return .empty
        }
        if let answer = answers[sent] {
            return .words(answer)
        }
        return .asking
    }

    // Every ask reads first. The list in hand may have changed since, and asking about it would be paid for twice.
    private func fresh() -> EngineRecord?
    {
        let now = read()
        if listed != now {
            listed = now
        }
        guard case .record(let record) = now else {
            return nil
        }
        return record
    }

    private func want(_ record: EngineRecord, _ span: Int?, drop: String? = nil) -> Task<Void, Never>?
    {
        guard let sent = message(record, span) else {
            return nil
        }
        if sent == drop {
            answers.removeValue(forKey: sent)
        }
        // "No key" asked nobody, so it is never the last word: a key the phone could not open then may open now.
        let inHand = answers[sent].map { $0.why != "no key" } ?? false
        guard !inHand, !asking.contains(sent) else {
            return nil
        }
        asking.insert(sent)
        let call = generation
        let models = calledOff(models(), after: call)
        return Task {
            // The settings changed before this ask began. Its answer would be dropped, so nobody is asked.
            guard call == generation else {
                return
            }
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
            heard(answer, models)
        }
    }

    @discardableResult public func front() -> Task<Void, Never>?
    {
        guard let record = fresh() else {
            return nil
        }
        return want(record, nil)
    }

    /// A review was tapped. With no list to read there is no review, and nobody is asked.
    @discardableResult public func open(_ span: Int) -> Task<Void, Never>?
    {
        look(span, again: false)
    }

    /// `Ask again` drops the answer it stands under, and no other. A list that changed since is another message.
    @discardableResult public func again(_ span: Int?) -> Task<Void, Never>?
    {
        if let span {
            return look(span, again: true)
        }
        var shown: String?
        if case .record(let record) = listed {
            shown = message(record, nil)
        }
        guard let record = fresh() else {
            return nil
        }
        return want(record, nil, drop: shown)
    }

    private func look(_ span: Int, again: Bool) -> Task<Void, Never>?
    {
        let shown = again ? reviews[span].flatMap { message($0, span) } : nil
        guard let record = fresh() else {
            reviews[span] = nil
            return nil
        }
        reviews[span] = record
        return want(record, span, drop: shown)
    }

    /// Nil when nothing was sent: no words, a talk under way, or no list to read. The box keeps the words then.
    @discardableResult public func ask(_ words: String) -> Task<Void, Never>?
    {
        let words = EngineText.trim(words)
        guard !words.isEmpty, !talking, case .record = listed, let record = fresh() else {
            return nil
        }
        let call = generation
        let earlier = said
        talk.append(.yours(words))
        talking = true
        let models = calledOff(models(), after: call)
        let task = Task {
            let answer = await Engine.talk(record, message: words, said: earlier, models: models)
            talk.append(.back(answer))
            talking = false
            // Signed in again since, an old no is not about this sign-in.
            if call == generation {
                heard(answer, models)
            }
        }
        // Today is showing, so a list that changed gets its line as it would on coming to the front.
        _ = want(record, nil)
        return task
    }

    // An answer that came with the person's own key says nothing about the sign-in. One through the server does,
    // whether its words passed the check or not: the server let this phone in.
    private func heard(_ answer: Answer, _ models: [EngineModel])
    {
        let why = (answer.why ?? "").components(separatedBy: ", ")
        if why.contains("server: out") {
            signedOut = true
        } else if models.contains(where: \.server), answer.from == "model" || why.contains(where: { $0.contains(": check ") }) {
            signedOut = false
        }
    }

    /// The app left the front. An ask under way goes on, but a model that fails from now is the last one asked.
    public func away()
    {
        aways += 1
    }

    @discardableResult public func paid() -> Task<Void, Never>?
    {
        guard case .record(let record) = listed, let sent = message(record, nil),
              answers[sent]?.why == "server: pay" else {
            return nil
        }
        answers.removeValue(forKey: sent)
        return front()
    }

    // A call the phone cut short looks like a model that is down. The next model would be paid for an
    // answer nobody is looking at, so the ask is called off, and the engine asks nobody else.
    // So is an ask from before a settings change, second try and next model alike: nothing more is sent for it.
    private func calledOff(_ models: [EngineModel], after call: Int) -> [EngineModel]
    {
        let left = aways
        return models.map { model in
            EngineModel(name: model.name, server: model.server) { [weak self] system, user in
                guard await self?.generation == call else {
                    withUnsafeCurrentTask { $0?.cancel() }
                    throw ModelError("timeout", server: model.server)
                }
                do {
                    return try await model.ask(system, user)
                } catch {
                    if await self?.aways != left {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                    throw error
                }
            }
        }
    }

    /// The settings changed. What the server last said of the sign-in stands, unless that is what changed.
    public func forget(account: Bool = false)
    {
        generation += 1
        answers.removeAll()
        asking.removeAll()
        reviews.removeAll()
        if account {
            signedOut = false
        }
    }
}
