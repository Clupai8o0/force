import Observation

@MainActor @Observable
public final class Door
{
    public enum Step: Sendable
    {
        case terms, mail, code, done
    }

    public enum Problem: CaseIterable, Sendable
    {
        case mail, wait, code, old, down, save

        public var words: String {
            switch self {
            case .mail: return "That doesn't look like an email address."
            case .wait: return "Wait a while, then try again."
            case .code: return "That code didn't work. Check it, or send another."
            case .old: return "Update Force Engine to sign in."
            case .down: return "Couldn't reach Force's server."
            case .save: return "Couldn't save the sign-in."
            }
        }
    }

    public private(set) var step: Step = .terms
    public private(set) var busy = false
    public private(set) var problem: Problem?
    public private(set) var mail = ""
    @ObservationIgnored private let server: Server
    @ObservationIgnored private let save: (String) -> Bool

    public init(_ server: Server, save: @escaping (String) -> Bool)
    {
        self.server = server
        self.save = save
    }

    public func agree()
    {
        guard !busy, step == .terms else {
            return
        }
        step = .mail
    }

    @discardableResult public func send(_ mail: String) -> Task<Void, Never>?
    {
        let mail = EngineText.trim(mail).lowercased()
        guard !busy, step == .mail, !mail.isEmpty else {
            return nil
        }
        self.mail = mail
        return sendCode()
    }

    @discardableResult public func another() -> Task<Void, Never>?
    {
        guard !busy, step == .code else {
            return nil
        }
        return sendCode()
    }

    private func sendCode() -> Task<Void, Never>
    {
        busy = true
        problem = nil
        return Task {
            do {
                try await server.code(mail)
                step = .code
            } catch {
                switch (error as? ModelError)?.why {
                case "mail": problem = .mail
                case "wait": problem = .wait
                default: problem = .down
                }
            }
            busy = false
        }
    }

    public func back()
    {
        guard !busy, step == .code else {
            return
        }
        problem = nil
        step = .mail
    }

    @discardableResult public func enter(_ code: String) -> Task<Void, Never>?
    {
        let code = EngineText.trim(code).filter { !EngineText.trim(String($0)).isEmpty }
        guard !busy, step == .code, !code.isEmpty else {
            return nil
        }
        busy = true
        problem = nil
        // The tap counts even if its screen has gone before the answer lands.
        return Task {
            do {
                let token = try await server.session(mail, code)
                if save(token) {
                    step = .done
                } else {
                    problem = .save
                    _ = await server.leave(token)
                }
            } catch {
                switch (error as? ModelError)?.why {
                case "code": problem = .code
                case "old": problem = .old
                case "wait": problem = .wait
                default: problem = .down
                }
            }
            busy = false
        }
    }
}
