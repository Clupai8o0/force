import Foundation

public struct ModelError: Error, Equatable, Sendable
{
    public let why: String
    public let server: Bool

    public init(_ why: String, server: Bool = false)
    {
        self.why = why
        self.server = server
    }
}

public struct EngineModel: Sendable
{
    public let name: String
    /// Asked through Force's server, not with a key of the person's own.
    public let server: Bool
    public let ask: @Sendable (_ system: String, _ user: String) async throws -> String

    public init(name: String, server: Bool = false, ask: @escaping @Sendable (_ system: String, _ user: String) async throws -> String)
    {
        self.name = name
        self.server = server
        self.ask = ask
    }
}

public struct Reply: Sendable
{
    public let status: Int
    public let body: Data

    public init(status: Int, body: Data)
    {
        self.status = status
        self.body = body
    }
}

public typealias Fetcher = @Sendable (URLRequest) async throws -> Reply

public enum Models: Sendable
{
    public static func waitFor(_ seconds: Double) -> Int
    {
        guard seconds > 0 else {
            return 60000
        }
        let milliseconds = seconds * 1000
        return Int(min(max(floor(milliseconds + 0.5), 1), 600000))
    }

    // A redirect would carry the key to another address. The 3xx answer is the answer.
    private final class NoRedirect: NSObject, URLSessionTaskDelegate
    {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest?
        {
            nil
        }
    }

    public static let web: Fetcher = { request in
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request, delegate: NoRedirect())
        guard let http = response as? HTTPURLResponse else {
            throw ModelError("bad")
        }
        // Only the status matters on failure. Don't wait for the rest of a provider's error message, or keep it.
        guard http.statusCode == 200 else {
            return Reply(status: http.statusCode, body: Data())
        }
        var body = Data()
        do {
            for try await byte in bytes {
                body.append(byte)
            }
        } catch let error as URLError where error.code == .timedOut || error.code == .cancelled {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // A 200 whose body stops is bad JSON, as it is in the other two engines.
            return Reply(status: 200, body: Data())
        }
        return Reply(status: 200, body: body)
    }

    static func statusWhy(_ status: Int) -> String
    {
        switch status {
        case 401, 403: return "auth"
        case 402: return "pay"
        case 429: return "limit"
        case 500...: return "down"
        default: return "bad"
        }
    }

    static func send<Value: Sendable>(_ request: URLRequest, _ fetch: @escaping Fetcher, _ milliseconds: Int,
                             server: Bool = false, statusWhy: @escaping @Sendable (Int) -> String = Models.statusWhy,
                             read: @escaping @Sendable (Data) throws -> Value) async throws -> Value
    {
        if Task.isCancelled {
            throw ModelError("timeout", server: server)
        }
        let deadline = ContinuousClock.now.advanced(by: .milliseconds(milliseconds))
        let race = Deadline<Value>(server: server)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume(throwing: ModelError("timeout", server: server))
                    return
                }
                Task {
                    await race.start(continuation, deadline: deadline) {
                        let reply: Reply
                        do {
                            try Task.checkCancellation()
                            reply = try await fetch(request)
                            try Task.checkCancellation()
                        } catch {
                            let timeout = error is CancellationError
                                || (error as? URLError).map { $0.code == .timedOut || $0.code == .cancelled } == true
                            throw ModelError(timeout ? "timeout" : "down", server: server)
                        }
                        if reply.status != 200 {
                            throw ModelError(statusWhy(reply.status), server: server)
                        }
                        return try read(reply.body)
                    }
                }
            }
        } onCancel: {
            Task { await race.cancel() }
        }
    }

    // A fetcher may ignore cancellation. Return at the deadline even then.
    private actor Deadline<Value: Sendable>
    {
        private var continuation: CheckedContinuation<Value, any Error>?
        private var worker: Task<Void, Never>?
        private var timer: Task<Void, Never>?
        private var finished = false
        private var deadline: ContinuousClock.Instant?
        private let server: Bool

        init(server: Bool)
        {
            self.server = server
        }

        func start(_ continuation: CheckedContinuation<Value, any Error>, deadline: ContinuousClock.Instant,
                   operation: @escaping @Sendable () async throws -> Value)
        {
            if finished || ContinuousClock.now >= deadline {
                continuation.resume(throwing: ModelError("timeout", server: server))
                return
            }
            self.deadline = deadline
            self.continuation = continuation
            worker = Task {
                do {
                    complete(.success(try await operation()))
                } catch {
                    complete(.failure(error))
                }
            }
            timer = Task {
                do {
                    try await Task.sleep(until: deadline, clock: .continuous)
                    complete(.failure(ModelError("timeout", server: server)))
                } catch {
                    // The answer won, so the timer has no more work.
                }
            }
        }

        func cancel()
        {
            complete(.failure(ModelError("timeout", server: server)))
        }

        private func complete(_ result: Result<Value, any Error>)
        {
            guard !finished else {
                return
            }
            finished = true
            let waiting = continuation
            continuation = nil
            worker?.cancel()
            timer?.cancel()
            worker = nil
            timer = nil
            if let deadline, ContinuousClock.now >= deadline {
                waiting?.resume(throwing: ModelError("timeout", server: server))
            } else {
                waiting?.resume(with: result)
            }
        }
    }

    // Foundation accepts trailing commas; a provider's JSON must follow JavaScript's grammar.
    private struct JSONSyntax
    {
        private enum State
        {
            case value, done, arrayFirst, arrayValue, arrayAfter, objectFirst, objectKey, objectColon, objectAfter
        }

        let bytes: [UInt8]
        private var at = 0

        init(_ text: String)
        {
            bytes = Array(text.utf8)
        }

        private mutating func space()
        {
            while at < bytes.count && [9, 10, 13, 32].contains(bytes[at]) {
                at += 1
            }
        }

        private mutating func take(_ byte: UInt8) -> Bool
        {
            guard at < bytes.count, bytes[at] == byte else {
                return false
            }
            at += 1
            return true
        }

        private mutating func string() -> Bool
        {
            guard take(34) else {
                return false
            }
            while at < bytes.count {
                let byte = bytes[at]
                at += 1
                if byte == 34 {
                    return true
                }
                if byte < 32 {
                    return false
                }
                if byte == 92 {
                    guard at < bytes.count else {
                        return false
                    }
                    let escaped = bytes[at]
                    at += 1
                    if escaped == 117 {
                        for _ in 0..<4 {
                            guard at < bytes.count, (48...57).contains(bytes[at])
                                || (65...70).contains(bytes[at]) || (97...102).contains(bytes[at]) else {
                                return false
                            }
                            at += 1
                        }
                    } else if ![34, 47, 92, 98, 102, 110, 114, 116].contains(escaped) {
                        return false
                    }
                }
            }
            return false
        }

        private mutating func digits() -> Bool
        {
            let start = at
            while at < bytes.count && (48...57).contains(bytes[at]) {
                at += 1
            }
            return at > start
        }

        private mutating func number() -> Bool
        {
            _ = take(45)
            if !take(48) && !digits() {
                return false
            }
            if take(46) && !digits() {
                return false
            }
            if take(101) || take(69) {
                if !take(43) {
                    _ = take(45)
                }
                if !digits() {
                    return false
                }
            }
            return true
        }

        mutating func valid() -> Bool
        {
            var states: [State] = [.done, .value]
            while let state = states.popLast() {
                space()
                switch state {
                case .done:
                    return at == bytes.count
                case .value:
                    guard at < bytes.count else {
                        return false
                    }
                    switch bytes[at] {
                    case 123:
                        at += 1
                        states.append(.objectFirst)
                    case 91:
                        at += 1
                        states.append(.arrayFirst)
                    case 34:
                        if !string() { return false }
                    case 116, 102, 110:
                        let literal = Array((bytes[at] == 116 ? "true" : (bytes[at] == 102 ? "false" : "null")).utf8)
                        guard literal.count <= bytes.count - at, bytes[at..<(at + literal.count)].elementsEqual(literal) else {
                            return false
                        }
                        at += literal.count
                    case 45, 48...57:
                        if !number() { return false }
                    default:
                        return false
                    }
                case .arrayFirst:
                    if !take(93) {
                        states.append(contentsOf: [.arrayAfter, .value])
                    }
                case .arrayValue:
                    states.append(contentsOf: [.arrayAfter, .value])
                case .arrayAfter:
                    if !take(93) {
                        guard take(44) else { return false }
                        states.append(.arrayValue)
                    }
                case .objectFirst:
                    if !take(125) {
                        states.append(.objectKey)
                    }
                case .objectKey:
                    guard string() else { return false }
                    states.append(.objectColon)
                case .objectColon:
                    guard take(58) else { return false }
                    states.append(contentsOf: [.objectAfter, .value])
                case .objectAfter:
                    if !take(125) {
                        guard take(44) else { return false }
                        states.append(.objectKey)
                    }
                }
            }
            return false
        }
    }

    static func object(_ body: Data) throws -> [String: Any]
    {
        // Fetch decodes as UTF-8, drops its BOM, and replaces invalid byte sequences.
        var text = String(decoding: body, as: UTF8.self)
        if text.unicodeScalars.first?.value == 0xFEFF {
            text = String(text.unicodeScalars.dropFirst())
        }
        var syntax = JSONSyntax(text)
        guard syntax.valid(), let value = try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed]),
              let object = value as? [String: Any] else {
            throw ModelError("bad")
        }
        return object
    }

    static func request(_ address: String, _ headers: [String: String], _ body: [String: Any], _ seconds: Double) throws -> URLRequest
    {
        guard let url = URL(string: address) else {
            throw ModelError("bad")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.allHTTPHeaderFields = headers
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = Double(waitFor(seconds)) / 1000
        return request
    }

    public static func claude(key: String, model: String = "claude-opus-5-6", effort: String = "medium",
                              seconds: Double = 60, fetch: @escaping Fetcher = Models.web) -> EngineModel
    {
        EngineModel(name: "claude") { system, user in
            let headers = ["x-api-key": key, "anthropic-version": "2026-10-21",
                "anthropic-beta": "server-side-fallback-2026-07-01", "content-type": "application/json"]
            let body: [String: Any] = [
                "model": model, "max_tokens": 16000,
                "system": [["type": "text", "text": system, "cache_control": ["type": "ephemeral"]]],
                "messages": [["role": "user", "content": user]],
                "output_config": ["effort": effort], "fallbacks": "default",
            ]
            let request = try request("https://api.anthropic.com/v1/messages", headers, body, seconds)
            return try await send(request, fetch, waitFor(seconds)) { data in
                let answer = try object(data)
                guard let content = answer["content"] as? [Any] else {
                    throw ModelError("bad")
                }
                if answer["stop_reason"] as? String == "refusal" {
                    throw ModelError("refused")
                }
                if answer["stop_reason"] as? String == "max_tokens" {
                    throw ModelError("cut")
                }
                let words = content.compactMap { item -> String? in
                    guard let block = item as? [String: Any], block["type"] as? String == "text" else {
                        return nil
                    }
                    return block["text"] as? String
                }.joined()
                let result = EngineText.trim(words)
                if result.isEmpty {
                    throw ModelError("empty")
                }
                return result
            }
        }
    }

    public static func gpt(key: String, model: String = "gpt-6.3-astra", effort: String = "medium",
                           seconds: Double = 60, fetch: @escaping Fetcher = Models.web) -> EngineModel
    {
        EngineModel(name: "gpt") { system, user in
            let headers = ["authorization": "Bearer \(key)", "content-type": "application/json"]
            let body: [String: Any] = ["model": model, "instructions": system, "input": user,
                "reasoning": ["effort": effort], "max_output_tokens": 25000, "store": false]
            let request = try request("https://api.openai.com/v1/responses", headers, body, seconds)
            return try await send(request, fetch, waitFor(seconds)) { data in
                let answer = try object(data)
                if answer["status"] as? String == "incomplete" {
                    throw ModelError("cut")
                }
                if answer["status"] as? String == "failed" {
                    throw ModelError("down")
                }
                guard let output = answer["output"] as? [Any] else {
                    throw ModelError("bad")
                }
                var refused = false
                var words: [String] = []
                for value in output {
                    guard let item = value as? [String: Any], item["type"] as? String == "message",
                          let content = item["content"] as? [Any] else {
                        continue
                    }
                    for value in content {
                        guard let part = value as? [String: Any] else {
                            continue
                        }
                        if part["type"] as? String == "refusal" {
                            refused = true
                        } else if part["type"] as? String == "output_text", let text = part["text"] as? String {
                            words.append(text)
                        }
                    }
                }
                if refused {
                    throw ModelError("refused")
                }
                let result = EngineText.trim(words.joined())
                if result.isEmpty {
                    throw ModelError("empty")
                }
                return result
            }
        }
    }
}
