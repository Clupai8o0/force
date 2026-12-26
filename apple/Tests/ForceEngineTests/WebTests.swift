@testable import ForceEngine
import Foundation
import Network
import Testing

// A server of this Mac's own that gives every caller the same bytes. Nothing leaves the machine.
private final class LocalServer: @unchecked Sendable
{
    enum After
    {
        case close, hold
    }

    private let listener: NWListener
    private let answer: Data
    private let after: After
    private let queue = DispatchQueue(label: "force.engine.tests.server")
    private let lock = NSLock()
    private var callers: [NWConnection] = []
    private var heads: [String] = []
    private var settled = false

    init(_ answer: String, then after: After = .close) throws
    {
        self.answer = Data(answer.utf8)
        self.after = after
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters)
    }

    var count: Int {
        lock.withLock { callers.count }
    }

    // What the callers sent before their bodies.
    var asked: [String] {
        lock.withLock { heads }
    }

    func start() async throws -> UInt16
    {
        listener.newConnectionHandler = { [self] caller in
            lock.withLock { callers.append(caller) }
            caller.start(queue: queue)
            read(caller, Data())
        }
        return try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { [self] state in
                switch state {
                case .ready:
                    settle { continuation.resume(returning: listener.port?.rawValue ?? 0) }
                case .failed(let error), .waiting(let error):
                    settle { continuation.resume(throwing: error) }
                case .cancelled:
                    settle { continuation.resume(throwing: CancellationError()) }
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }
    }

    func stop()
    {
        listener.cancel()
        lock.withLock { callers }.forEach { $0.cancel() }
    }

    private func settle(_ resume: () -> Void)
    {
        let first = lock.withLock {
            defer { settled = true }
            return !settled
        }
        if first {
            resume()
        }
    }

    private func read(_ caller: NWConnection, _ soFar: Data)
    {
        caller.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [self] data, _, done, error in
            var request = soFar
            request.append(data ?? Data())
            if let head = whole(request) {
                lock.withLock { heads.append(head) }
                caller.send(content: answer, completion: .contentProcessed { [after] _ in
                    if after == .close {
                        caller.cancel()
                    }
                })
            } else if done || error != nil {
                caller.cancel()
            } else {
                read(caller, request)
            }
        }
    }

    // The headers, once as many bytes as they promise have followed them.
    private func whole(_ request: Data) -> String?
    {
        guard let end = request.range(of: Data("\r\n\r\n".utf8)) else {
            return nil
        }
        let head = String(decoding: request[..<end.lowerBound], as: UTF8.self)
        let length = head.lowercased().split(separator: "\r\n")
            .first { $0.hasPrefix("content-length:") }
            .flatMap { Int($0.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) } ?? 0
        return request.count - end.upperBound >= length ? head : nil
    }
}

// Both providers name the type. Without it the system holds the status back until it has seen some body.
private func page(_ status: String, _ headers: [String] = [], body: String = "", promised: Int? = nil) -> String
{
    let lines = ["HTTP/1.1 \(status)", "Content-Type: application/json",
        "Content-Length: \(promised ?? body.utf8.count)", "Connection: close"] + headers
    return lines.joined(separator: "\r\n") + "\r\n\r\n" + body
}

// The real web call, with only the address changed to this Mac's own.
private func local(_ port: UInt16) -> Fetcher
{
    { request in
        var moved = request
        moved.url = URL(string: "http://127.0.0.1:\(port)/")
        return try await Models.web(moved)
    }
}

private func json(_ value: [String: Any]) throws -> String
{
    String(decoding: try JSONSerialization.data(withJSONObject: value), as: UTF8.self)
}

// One at a time: each test opens ports, and a deadline is the only thing that ends a failure.
@Suite(.serialized) struct WebTests
{
    @Test(arguments: Provider.allCases)
    func readsARealAnswer(_ provider: Provider) async throws
    {
        let server = try LocalServer(page("200 OK", body: try json(provider.answer)))
        let port = try await server.start()
        defer { server.stop() }
        let words = try await provider.make(seconds: 8, fetch: local(port)).ask("rules", "question")
        #expect(words == "first second")
        let head = try #require(server.asked.first).lowercased()
        #expect(head.hasPrefix("post / http/1.1"))
        #expect(head.contains(provider == .claude ? "x-api-key: sk-test-not-a-real-key" : "authorization: bearer sk-test-not-a-real-key"))
        #expect(!head.contains("cookie:"))
    }

    // Followed, the key would arrive at the second address.
    @Test(arguments: Provider.allCases)
    func neverFollowsARedirect(_ provider: Provider) async throws
    {
        let second = try LocalServer(page("200 OK", body: try json(provider.answer)))
        let there = try await second.start()
        defer { second.stop() }
        for status in ["301 Moved Permanently", "302 Found", "303 See Other", "307 Temporary Redirect", "308 Permanent Redirect"] {
            let first = try LocalServer(page(status, ["Location: http://127.0.0.1:\(there)/"]))
            let here = try await first.start()
            defer { first.stop() }
            await #expect(throws: ModelError("bad"), "\(status)") {
                try await provider.make(seconds: 8, fetch: local(here)).ask("rules", "question")
            }
            #expect(first.count == 1, "\(status)")
        }
        #expect(second.count == 0)
    }

    // The body is promised and stops after a byte. Waiting for the rest would end as `timeout`.
    // The system hands the status over with the body's first byte, never before it.
    @Test(arguments: Provider.allCases)
    func judgesTheStatusBeforeTheBody(_ provider: Provider) async throws
    {
        let codes = [("401 Unauthorized", "auth"), ("402 Payment Required", "pay"), ("429 Too Many Requests", "limit"),
            ("500 Internal Server Error", "down"), ("404 Not Found", "bad")]
        for (status, why) in codes {
            let server = try LocalServer(page(status, body: "{", promised: 400), then: .hold)
            let port = try await server.start()
            defer { server.stop() }
            await #expect(throws: ModelError(why), "\(status)") {
                try await provider.make(seconds: 8, fetch: local(port)).ask("rules", "question")
            }
        }
    }

    @Test(arguments: Provider.allCases)
    func anAnswerThatStopsIsBad(_ provider: Provider) async throws
    {
        let whole = try json(provider.answer)
        let server = try LocalServer(page("200 OK", body: String(whole.prefix(10)), promised: whole.utf8.count))
        let port = try await server.start()
        defer { server.stop() }
        await #expect(throws: ModelError("bad")) {
            try await provider.make(seconds: 8, fetch: local(port)).ask("rules", "question")
        }
    }

    @Test(arguments: Provider.allCases)
    func anAnswerThatStallsIsATimeout(_ provider: Provider) async throws
    {
        let whole = try json(provider.answer)
        let server = try LocalServer(page("200 OK", body: String(whole.prefix(10)), promised: whole.utf8.count), then: .hold)
        let port = try await server.start()
        defer { server.stop() }
        await #expect(throws: ModelError("timeout")) {
            try await provider.make(seconds: 1, fetch: local(port)).ask("rules", "question")
        }
    }
}
