@testable import ForceEngine
import Foundation
import Testing

actor ServerFetch
{
    private var replies: [Reply]
    private(set) var calls: [URLRequest] = []
    private var held = false
    private var waiting: CheckedContinuation<Void, Never>?

    init(_ bodies: [String] = ["{}"], status: Int = 200)
    {
        replies = bodies.map { Reply(status: status, body: Data($0.utf8)) }
    }

    nonisolated var fetch: Fetcher {
        { request in try await self.take(request) }
    }

    private func take(_ request: URLRequest) async throws -> Reply
    {
        calls.append(request)
        if held {
            await withCheckedContinuation { waiting = $0 }
        }
        guard !replies.isEmpty else {
            throw ModelError("unexpected call")
        }
        return replies.removeFirst()
    }

    func hold()
    {
        held = true
    }

    func release()
    {
        held = false
        waiting?.resume()
        waiting = nil
    }

    func until(_ count: Int) async throws
    {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while calls.count < count, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(2))
        }
        try #require(calls.count >= count, "The request did not start")
    }
}

struct ServerTests
{
    private let statuses = [201, 204, 301, 302, 307, 308, 400, 401, 402, 403, 404, 426, 429, 500, 503, 599]
    private let token = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    private let record = EngineRecord(today: "2026-12-25", habits: [
        EngineHabit(id: "a", name: "Floss", marks: String(repeating: "x", count: 32) + "ooo"),
    ])

    @Test func addresses()
    {
        for address in ["https://force.example", "https://force.example/", "https://force.example/base/", "HTTPS://force.example",
                        "http://127.0.0.1:8787", "http://127.0.0.1:1", "http://127.0.0.1:65535", "http://127.0.0.1/base"] {
            #expect(Server(address) != nil)
        }
        for address in ["", " ", "force.example", "/path", "https://", "https:///path", "http://force.example",
                        "http://localhost:8787", "http://127.0.0.2", "http://127.0.0.1.example", "http://127.0.0.1.",
                        "http://[::1]", "ftp://force.example", "https://user:pass@force.example",
                        "http://127.0.0.1:0", "http://127.0.0.1:65536", "http://127.0.0.1:99999"] {
            #expect(Server(address) == nil)
        }
    }

    @Test(arguments: ["https://force.example", "https://force.example/", "https://force.example/base", "https://force.example/base/"])
    func requests(_ address: String) async throws
    {
        let fetch = ServerFetch(["{}", #"{"token":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"}"#, "{}", "{}", #"{"text":" first "}"#, #"{"text":" second "}"#])
        let server = try #require(Server(address, fetch: fetch.fetch))
        try await server.code("person@example.test")
        #expect(try await server.session("person@example.test", "123456") == token)
        #expect(await server.leave(token))
        #expect(await server.forget(token))
        let models = server.models(token)
        #expect(models.map(\.name) == ["claude", "gpt"])
        #expect(try await models[0].ask("rules that must stay here", "question") == "first")
        #expect(try await models[1].ask("rules that must stay here", "question") == "second")
        let calls = await fetch.calls
        try #require(calls.count == 6)
        let paths = ["code", "session", "leave", "forget", "ask", "ask"]
        let bodies: [[String: Any]] = [
            ["mail": "person@example.test"], ["mail": "person@example.test", "code": "123456", "terms": 2],
            [:], [:], ["by": "claude", "message": "question"], ["by": "gpt", "message": "question"],
        ]
        for index in calls.indices {
            let call = calls[index]
            let prefix = address.hasSuffix("/") ? String(address.dropLast()) : address
            #expect(call.url?.absoluteString == prefix + "/v1/" + paths[index])
            #expect(call.httpMethod == "POST")
            #expect(call.timeoutInterval == 60)
            var headers = ["content-type": "application/json"]
            if index >= 2 {
                headers["authorization"] = "Bearer " + token
            }
            #expect(Dictionary(uniqueKeysWithValues: (call.allHTTPHeaderFields ?? [:]).map { ($0.key.lowercased(), $0.value) }) == headers)
            let body = try JSONSerialization.jsonObject(with: #require(call.httpBody)) as? NSDictionary
            #expect(body?.isEqual(to: bodies[index]) == true)
        }
    }

    @Test func everyStatusForEveryCall() async throws
    {
        for status in statuses {
            let fetch = ServerFetch(Array(repeating: #"{"why":"private response"}"#, count: 6), status: status)
            let server = try #require(Server("https://force.example", fetch: fetch.fetch))
            let general = status >= 500 ? "down" : "bad"
            let code = status == 400 ? "mail" : (status == 429 ? "wait" : general)
            await #expect(throws: ModelError(code, server: true)) { try await server.code("person@example.test") }
            let session = status == 401 ? "code" : (status == 426 ? "old" : (status == 429 ? "wait" : general))
            await #expect(throws: ModelError(session, server: true)) { try await server.session("person@example.test", "123456") }
            #expect(await server.leave(token) == (status == 401))
            #expect(await server.forget(token) == (status == 401))
            let ask = status == 401 ? "out" : (status == 402 ? "pay" : (status == 429 ? "day" : general))
            for model in server.models(token) {
                await #expect(throws: ModelError(ask, server: true)) { try await model.ask("rules", "question") }
            }
            #expect(await fetch.calls.count == 6)
        }
    }

    @Test func endingUsesTheStatusAlone() async throws
    {
        for status in [200, 401] {
            let fetch = ServerFetch(["not JSON", ""], status: status)
            let server = try #require(Server("https://force.example", fetch: fetch.fetch))
            #expect(await server.leave(token))
            #expect(await server.forget(token))
        }
    }

    @Test func badSuccessBodies() async throws
    {
        for body in ["", "not JSON", "null", "[]", "true", #"{"token":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",}"#] {
            let fetch = ServerFetch(Array(repeating: body, count: 4))
            let server = try #require(Server("https://force.example", fetch: fetch.fetch))
            await #expect(throws: ModelError("bad", server: true)) { try await server.code("person@example.test") }
            await #expect(throws: ModelError("bad", server: true)) { try await server.session("person@example.test", "123456") }
            for model in server.models(token) {
                await #expect(throws: ModelError("bad", server: true)) { try await model.ask("rules", "question") }
            }
        }
        for body in ["{}", #"{"token":null}"#, #"{"token":42}"#, #"{"token":" \n "}"#] {
            let fetch = ServerFetch([body])
            let server = try #require(Server("https://force.example", fetch: fetch.fetch))
            await #expect(throws: ModelError("bad", server: true)) { try await server.session("person@example.test", "123456") }
        }
    }

    @Test func modelReasonsStayModelReasons() async throws
    {
        for why in Engine.wrongs {
            let body = try JSONSerialization.data(withJSONObject: ["why": why])
            let fetch: Fetcher = { _ in Reply(status: 200, body: body) }
            let server = try #require(Server("https://force.example", fetch: fetch))
            for model in server.models(token) {
                await #expect(throws: ModelError(why)) {
                    try await model.ask("rules", "question")
                }
            }
        }
        for body in ["{}", #"{"text":"  "}"#, #"{"text":42}"#, #"{"why":42}"#, #"{"why":null}"#, #"{"why":"unknown"}"#,
                     #"{"why":"day"}"#, #"{"why":"out"}"#, #"{"why":"private typed text","text":"answer"}"#] {
            let fetch = ServerFetch([body])
            let server = try #require(Server("https://force.example", fetch: fetch.fetch))
            await #expect(throws: ModelError("bad", server: true)) { try await server.models(token)[0].ask("rules", "question") }
        }
    }

    @Test func sessionTokensAre32BytesInBase64url() async throws
    {
        for token in ["!", String(repeating: "A", count: 42), String(repeating: "A", count: 44),
                      String(repeating: "A", count: 42) + "B", String(repeating: "+", count: 43)] {
            let body = try JSONSerialization.data(withJSONObject: ["token": token])
            let fetch: Fetcher = { _ in Reply(status: 200, body: body) }
            let server = try #require(Server("https://force.example", fetch: fetch))
            await #expect(throws: ModelError("bad", server: true)) { try await server.session("person@example.test", "123456") }
        }
        let token = String(Data(repeating: 255, count: 32).base64EncodedString().dropLast()).replacingOccurrences(of: "/", with: "_")
        let body = try JSONSerialization.data(withJSONObject: ["token": token])
        let fetch: Fetcher = { _ in Reply(status: 200, body: body) }
        let server = try #require(Server("https://force.example", fetch: fetch))
        #expect(try await server.session("person@example.test", "123456") == token)
    }

    @Test func transportErrorsStayPrivate() async throws
    {
        let secret = "made-up-private-text"
        for (error, why) in [(NSError(domain: secret, code: 1), "down"), (URLError(.timedOut), "timeout"),
                             (URLError(.cancelled), "timeout"), (CancellationError(), "timeout")] as [(any Error, String)] {
            let fetch: Fetcher = { _ in throw error }
            let server = try #require(Server("https://force.example", fetch: fetch))
            await #expect(throws: ModelError(why, server: true)) { try await server.code(secret) }
            await #expect(throws: ModelError(why, server: true)) { try await server.session(secret, secret) }
            #expect(await server.leave(secret) == false)
            #expect(await server.forget(secret) == false)
            for model in server.models(secret) {
                do {
                    _ = try await model.ask(secret, secret)
                    Issue.record("Expected a failure")
                } catch {
                    #expect(error as? ModelError == ModelError(why, server: true))
                    #expect(!String(reflecting: error).contains(secret))
                }
            }
        }
    }

    @Test func cancellationAndDeadlineKeepTheServerFlag() async throws
    {
        let fetch = ServerFetch()
        let server = try #require(Server("https://force.example", fetch: fetch.fetch))
        let call = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await server.models(token)[0].ask("rules", "question")
        }
        await #expect(throws: ModelError("timeout", server: true)) { try await call.value }
        #expect(await fetch.calls.isEmpty)
        let request = URLRequest(url: try #require(URL(string: "https://force.example")))
        await #expect(throws: ModelError("timeout", server: true)) {
            try await Models.send(request, { _ in
                try await Task.sleep(for: .seconds(10))
                return Reply(status: 200, body: Data())
            }, 10, server: true) { _ in "unused" }
        }
    }

    @Test func serverFailureEndsAskingAndKeepsEarlierNotes() async throws
    {
        for why in ["out", "day", "pay", "down", "timeout", "bad", "private words"] {
            let earlier = EngineModel(name: "claude") { _, _ in throw ModelError("timeout") }
            let failed = EngineModel(name: "gpt") { _, _ in throw ModelError(why, server: true) }
            let unused = ServerFetch()
            let server = try #require(Server("https://force.example", fetch: unused.fetch))
            let models = [earlier, failed] + server.models(token)
            let answer = await Engine.line(record, models: models)
            #expect(answer.from == "record")
            #expect(answer.why == "claude: timeout, server: \(why == "private words" ? "bad" : why)")
            #expect(await unused.calls.isEmpty)
        }
        let fetch = ServerFetch(["ignored"], status: 429)
        let server = try #require(Server("https://force.example", fetch: fetch.fetch))
        #expect(await Engine.review(record, span: 7, models: server.models(token)).why == "server: day")
        #expect(await fetch.calls.count == 1)
    }

    @Test func aModelFailureThroughTheServerTriesTheNextModel() async throws
    {
        let fetch = ServerFetch([#"{"why":"timeout"}"#, #"{"text":"Floss was left open on Wednesday and Thursday."}"#])
        let server = try #require(Server("https://force.example", fetch: fetch.fetch))
        #expect(await Engine.line(record, models: server.models(token)).by == "gpt")
        #expect(await fetch.calls.count == 2)
    }

    @Test @MainActor func d45RetriesThroughTheServerAfterLeaving() async throws
    {
        let fetch = ServerFetch([#"{"text":"Floss was left open on Monday."}"#,
                                 #"{"text":"Floss was left open on Wednesday and Thursday."}"#])
        await fetch.hold()
        let server = try #require(Server("https://force.example", fetch: fetch.fetch))
        let desk = Desk(read: { .record(record) }, models: { server.models(token) })
        let task = try #require(desk.front())
        try await fetch.until(1)
        desk.away()
        await fetch.release()
        await task.value
        guard case .words(let answer) = desk.line else {
            Issue.record("Expected an answer")
            return
        }
        #expect(answer.from == "model")
        #expect(answer.by == "claude")
        let calls = await fetch.calls
        try #require(calls.count == 2)
        let firstBody = try #require(calls[0].httpBody)
        let secondBody = try #require(calls[1].httpBody)
        let first = try #require(JSONSerialization.jsonObject(with: firstBody) as? [String: String])
        let second = try #require(JSONSerialization.jsonObject(with: secondBody) as? [String: String])
        #expect(second["by"] == "claude")
        #expect(try #require(second["message"]).hasPrefix(try #require(first["message"])))
        #expect(try #require(second["message"]).contains("Write it again"))
    }

    @Test @MainActor func aModelThatFailsThroughTheServerAfterLeavingIsLast() async throws
    {
        let fetch = ServerFetch([#"{"why":"down"}"#])
        await fetch.hold()
        let server = try #require(Server("https://force.example", fetch: fetch.fetch))
        let desk = Desk(read: { .record(record) }, models: { server.models(token) })
        let task = try #require(desk.front())
        try await fetch.until(1)
        desk.away()
        await fetch.release()
        await task.value
        guard case .words(let answer) = desk.line else {
            Issue.record("Expected an answer")
            return
        }
        #expect(answer.why == "claude: down")
        #expect(await fetch.calls.count == 1)
    }
}
