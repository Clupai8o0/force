@testable import ForceEngine
import Foundation
import Testing

private enum Provider: String, CaseIterable, Sendable
{
    case claude, gpt

    var address: String {
        self == .claude ? "https://api.anthropic.com/v1/messages" : "https://api.openai.com/v1/responses"
    }

    var answer: [String: Any] {
        if self == .claude {
            return ["content": [["type": "thinking", "thinking": "skip"], ["type": "text", "text": "  first"], ["type": "text", "text": " second  "]]]
        }
        return ["output": [["type": "reasoning", "summary": "skip"],
            ["type": "message", "content": [["type": "output_text", "text": "  first"], ["type": "output_text", "text": " second  "]]]]]
    }

    func make(model: String? = nil, effort: String = "medium", seconds: Double = 60, fetch: @escaping Fetcher) -> EngineModel
    {
        if self == .claude {
            return Models.claude(key: "sk-test-not-a-real-key", model: model ?? "claude-opus-5-6", effort: effort, seconds: seconds, fetch: fetch)
        }
        return Models.gpt(key: "sk-test-not-a-real-key", model: model ?? "gpt-6.3-astra", effort: effort, seconds: seconds, fetch: fetch)
    }
}

private actor CapturedFetch
{
    private let reply: Reply
    private(set) var calls: [URLRequest] = []
    private(set) var cancelled = false
    private(set) var started = false
    private var cancellation: CheckedContinuation<Void, Never>?

    init(_ body: Data, status: Int = 200)
    {
        reply = Reply(status: status, body: body)
    }

    nonisolated var fetch: Fetcher {
        { request in await self.capture(request) }
    }

    private func capture(_ request: URLRequest) -> Reply
    {
        calls.append(request)
        return reply
    }

    func markStarted()
    {
        started = true
    }

    func markCancelled()
    {
        cancelled = true
        cancellation?.resume()
        cancellation = nil
    }

    func waitForCancellation() async
    {
        if !cancelled {
            await withCheckedContinuation { cancellation = $0 }
        }
    }
}

private func capture(_ body: [String: Any], status: Int = 200) throws -> CapturedFetch
{
    CapturedFetch(try JSONSerialization.data(withJSONObject: body), status: status)
}

private actor HeldReply
{
    private var waiting: CheckedContinuation<Reply, Never>?
    private var released = false

    func read() async -> Reply
    {
        if released {
            return Reply(status: 200, body: Data())
        }
        return await withCheckedContinuation { waiting = $0 }
    }

    func release()
    {
        released = true
        waiting?.resume(returning: Reply(status: 200, body: Data()))
        waiting = nil
    }
}

struct ModelsTests
{
    @Test(arguments: Provider.allCases)
    fileprivate func exactDefaults(_ provider: Provider) async throws
    {
        let captured = try capture(provider.answer)
        let model = provider.make(fetch: captured.fetch)
        #expect(model.name == provider.rawValue)
        #expect(try await model.ask("rules", "question") == "first second")
        let calls = await captured.calls
        #expect(calls.count == 1)
        let request = try #require(calls.first)
        #expect(request.url?.absoluteString == provider.address)
        #expect(request.httpMethod == "POST")
        let headers = Dictionary((request.allHTTPHeaderFields ?? [:]).map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { a, _ in a })
        let expectedHeaders = provider == .claude
            ? ["x-api-key": "sk-test-not-a-real-key", "anthropic-version": "2026-10-21", "anthropic-beta": "server-side-fallback-2026-07-01", "content-type": "application/json"]
            : ["authorization": "Bearer sk-test-not-a-real-key", "content-type": "application/json"]
        #expect(headers == expectedHeaders)
        let body = try JSONSerialization.jsonObject(with: #require(request.httpBody))
        let expected: [String: Any]
        if provider == .claude {
            expected = ["model": "claude-opus-5-6", "max_tokens": 16000,
                "system": [["type": "text", "text": "rules", "cache_control": ["type": "ephemeral"]]],
                "messages": [["role": "user", "content": "question"]], "output_config": ["effort": "medium"], "fallbacks": "default"]
        } else {
            expected = ["model": "gpt-6.3-astra", "instructions": "rules", "input": "question", "reasoning": ["effort": "medium"],
                "max_output_tokens": 25000, "store": false]
        }
        #expect((body as? NSDictionary)?.isEqual(to: expected) == true)
        #expect(request.timeoutInterval == 60)
    }

    @Test(arguments: Provider.allCases)
    fileprivate func customOptions(_ provider: Provider) async throws
    {
        let captured = try capture(provider.answer)
        let model = provider.make(model: "custom-model", effort: "high", seconds: 7, fetch: captured.fetch)
        _ = try await model.ask("rules", "question")
        let request = try #require(await captured.calls.first)
        let data = try #require(request.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(body["model"] as? String == "custom-model")
        let config = try #require(body[provider == .claude ? "output_config" : "reasoning"] as? [String: String])
        #expect(config["effort"] == "high")
        #expect(request.timeoutInterval == 7)
    }

    @Test(arguments: Provider.allCases)
    fileprivate func providerStatuses(_ provider: Provider) async throws
    {
        for (status, why) in [(401, "auth"), (403, "auth"), (402, "pay"), (429, "limit"), (500, "down"), (529, "down"), (400, "bad"), (404, "bad")] {
            let captured = try capture(["error": "provider detail"], status: status)
            await #expect(throws: ModelError(why), "\(provider) status \(status)") {
                try await provider.make(fetch: captured.fetch).ask("rules", "question")
            }
        }
    }

    @Test(arguments: Provider.allCases)
    fileprivate func malformedJSONAndShape(_ provider: Provider) async throws
    {
        await #expect(throws: ModelError("bad")) {
            try await provider.make(fetch: { _ in Reply(status: 200, body: Data("not json".utf8)) }).ask("rules", "question")
        }
        let wrong = try capture([provider == .claude ? "content" : "output": [:]])
        await #expect(throws: ModelError("bad")) { try await provider.make(fetch: wrong.fetch).ask("rules", "question") }
        for fragment in ["null", "true", "42", "[]", "\"text\""] {
            let data = Data(fragment.utf8)
            await #expect(throws: ModelError("bad"), "\(provider) fragment \(fragment)") {
                try await provider.make(fetch: { _ in Reply(status: 200, body: data) }).ask("rules", "question")
            }
        }
        let valid = String(decoding: try JSONSerialization.data(withJSONObject: provider.answer), as: UTF8.self)
        let trailing = String(valid.dropLast()) + ",}"
        let data = Data(trailing.utf8)
        await #expect(throws: ModelError("bad")) {
            try await provider.make(fetch: { _ in Reply(status: 200, body: data) }).ask("rules", "question")
        }
    }

    @Test(arguments: Provider.allCases)
    fileprivate func fetchErrors(_ provider: Provider) async
    {
        let errors: [(any Error, String)] = [(NSError(domain: "offline", code: 1), "down"),
            (URLError(.timedOut), "timeout"), (URLError(.cancelled), "timeout"), (CancellationError(), "timeout"),
            (ModelError("private provider text"), "down")]
        for (error, why) in errors {
            await #expect(throws: ModelError(why)) {
                try await provider.make(fetch: { _ in throw error }).ask("rules", "question")
            }
        }
    }

    // Fetch includes the body, so the same deadline covers its arrival.
    @Test(arguments: Provider.allCases)
    fileprivate func deadlineWhileBodyArrives(_ provider: Provider) async throws
    {
        let captured = try capture(provider.answer)
        let model = provider.make(seconds: 0.05, fetch: { _ in
            await captured.markStarted()
            do {
                try await Task.sleep(for: .seconds(10))
            } catch {
                await captured.markCancelled()
                throw error
            }
            return Reply(status: 200, body: Data())
        })
        await #expect(throws: ModelError("timeout")) { try await model.ask("rules", "question") }
        // On a busy machine the deadline can pass before the fetch starts. Then nothing is left to stop.
        if await captured.started {
            await captured.waitForCancellation()
            #expect(await captured.cancelled)
        }
    }

    @Test(arguments: Provider.allCases)
    fileprivate func deadlineDoesNotWaitForUncooperativeFetch(_ provider: Provider) async throws
    {
        let held = HeldReply()
        let captured = try capture(provider.answer)
        let model = provider.make(seconds: 0.05, fetch: { _ in
            await captured.markStarted()
            let reply = await held.read()
            if Task.isCancelled {
                await captured.markCancelled()
            }
            return reply
        })
        await #expect(throws: ModelError("timeout")) { try await model.ask("rules", "question") }
        await held.release()
        if await captured.started {
            await captured.waitForCancellation()
            #expect(await captured.cancelled)
        }
    }

    @Test(arguments: Provider.allCases)
    fileprivate func callerCancellation(_ provider: Provider) async
    {
        let model = provider.make(fetch: { _ in
            try await Task.sleep(for: .seconds(10))
            return Reply(status: 200, body: Data())
        })
        let call = Task { try await model.ask("rules", "question") }
        call.cancel()
        await #expect(throws: ModelError("timeout")) { try await call.value }
    }

    @Test(arguments: Provider.allCases)
    fileprivate func alreadyCancelledCallerDoesNotFetch(_ provider: Provider) async throws
    {
        let captured = try capture(provider.answer)
        let model = provider.make(fetch: captured.fetch)
        let call = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await model.ask("rules", "question")
        }
        await #expect(throws: ModelError("timeout")) { try await call.value }
        #expect(await captured.calls.isEmpty)
    }

    @Test(arguments: Provider.allCases)
    fileprivate func emptyOutput(_ provider: Provider) async throws
    {
        let empty = try capture([provider == .claude ? "content" : "output": []])
        await #expect(throws: ModelError("empty")) { try await provider.make(fetch: empty.fetch).ask("rules", "question") }
        let spaces: [String: Any] = provider == .claude ? ["content": [["type": "text", "text": "  "]]]
            : ["output": [["type": "message", "content": [["type": "output_text", "text": "  "]]]]]
        let captured = try capture(spaces)
        await #expect(throws: ModelError("empty")) { try await provider.make(fetch: captured.fetch).ask("rules", "question") }
    }

    @Test(arguments: Provider.allCases)
    fileprivate func errorsStayPrivate(_ provider: Provider) async throws
    {
        let secret = "sk-test-not-a-real-key"
        let captured = try capture(["error": secret], status: 401)
        do {
            _ = try await provider.make(fetch: captured.fetch).ask("rules", "question")
            Issue.record("Expected a failure")
        } catch {
            let failure = try #require(error as? ModelError)
            #expect(failure.why == "auth")
            #expect(!String(describing: error).contains(secret))
            #expect(!failure.why.contains(secret))
        }
    }

    @Test func wholeMilliseconds()
    {
        let cases: [(Double, Int)] = [(60, 60000), (12, 12000), (32.3, 32300), (1.005, 1005), (0.0004, 1), (0.001, 1),
            (600, 600000), (601, 600000), (5000000, 600000), (1e306, 600000), (.infinity, 600000),
            (.nan, 60000), (0, 60000), (-5, 60000), (0.0015, 2)]
        for (seconds, ms) in cases {
            #expect(Models.waitFor(seconds) == ms, "\(seconds)")
        }
    }

    @Test func oddWaitStillSends() async throws
    {
        for provider in Provider.allCases {
            for seconds in [32.3, 1.005, 5000000] {
                let captured = try capture(["error": "stop here"], status: 500)
                await #expect(throws: ModelError("down")) { try await provider.make(seconds: seconds, fetch: captured.fetch).ask("rules", "question") }
                #expect(await captured.calls.count == 1)
                #expect(try #require(await captured.calls.first).timeoutInterval == Double(Models.waitFor(seconds)) / 1000)
            }
        }
    }

    @Test func claudeStops() async throws
    {
        for (reason, why) in [("refusal", "refused"), ("max_tokens", "cut")] {
            let captured = try capture(["stop_reason": reason, "content": [["type": "text", "text": "answer"]]])
            await #expect(throws: ModelError(why)) { try await Provider.claude.make(fetch: captured.fetch).ask("rules", "question") }
        }
    }

    @Test func gptStops() async throws
    {
        let cases: [([String: Any], String)] = [(["status": "incomplete", "output": NSNull()], "cut"),
            (["status": "failed", "output": NSNull()], "down"),
            (["output": [["type": "message", "content": [["type": "refusal", "refusal": "blocked"], ["type": "output_text", "text": "answer"]]]]], "refused")]
        for (body, why) in cases {
            let captured = try capture(body)
            await #expect(throws: ModelError(why)) { try await Provider.gpt.make(fetch: captured.fetch).ask("rules", "question") }
        }
    }
}
