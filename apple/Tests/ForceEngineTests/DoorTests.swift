@testable import ForceEngine
import Foundation
import Testing

@MainActor
struct DoorTests
{
    private func door(_ fetch: ServerFetch, save: @escaping (String) -> Bool = { _ in true }) throws -> Door
    {
        Door(try #require(Server("https://force.example", fetch: fetch.fetch)), save: save)
    }

    private func finish(_ task: Task<Void, Never>?) async throws
    {
        await (try #require(task)).value
    }

    @Test func nothingBeforeAgreeAndBlankBoxesSendNothing() async throws
    {
        let fetch = ServerFetch()
        let door = try door(fetch)
        #expect(door.step == .terms)
        #expect(!door.busy)
        #expect(door.problem == nil)
        #expect(door.mail.isEmpty)
        #expect(door.send("person@example.test") == nil)
        #expect(door.enter("123456") == nil)
        #expect(door.another() == nil)
        door.back()
        #expect(door.step == .terms)
        door.agree()
        #expect(door.step == .mail)
        #expect(door.send(" \n\u{FEFF}") == nil)
        #expect(door.enter("123456") == nil)
        #expect(door.another() == nil)
        #expect(await fetch.calls.isEmpty)
        try await finish(door.send("person@example.test"))
        #expect(door.enter(" \n\u{FEFF}") == nil)
        #expect(await fetch.calls.count == 1)
    }

    @Test func allStepsAndTheExactNormalisedInput() async throws
    {
        let fetch = ServerFetch(["{}", "{}", "{}", #"{"token":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"}"#])
        var saved: [String] = []
        let door = try door(fetch) { saved.append($0); return true }
        door.agree()
        try await finish(door.send(" \nPerson@Example.Test\u{FEFF}"))
        #expect(door.step == .code)
        #expect(door.mail == "person@example.test")
        #expect(door.send("another@example.test") == nil)
        door.agree()
        #expect(door.step == .code)
        try await finish(door.another())
        #expect(door.step == .code)
        door.back()
        #expect(door.step == .mail)
        #expect(door.mail == "person@example.test")
        try await finish(door.send(door.mail))
        try await finish(door.enter(" \n1\u{A0}2\t3 4\u{2009}56\u{FEFF}"))
        #expect(door.step == .done)
        #expect(!door.busy)
        #expect(door.problem == nil)
        #expect(saved == ["AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"])
        door.agree()
        door.back()
        #expect(door.another() == nil)
        #expect(door.send("another@example.test") == nil)
        #expect(door.enter("654321") == nil)
        #expect(door.step == .done)
        let calls = await fetch.calls
        try #require(calls.count == 4)
        for call in calls.prefix(3) {
            #expect(try JSONSerialization.jsonObject(with: #require(call.httpBody)) as? [String: String] == ["mail": "person@example.test"])
        }
        let sessionBody = try #require(calls[3].httpBody)
        let session = try #require(JSONSerialization.jsonObject(with: sessionBody) as? [String: Any])
        #expect(session["code"] as? String == "123456")
        #expect(session["terms"] as? Int == Server.terms)
    }

    @Test func everyCallDoesNothingWhileBusy() async throws
    {
        let fetch = ServerFetch(["{}", #"{"token":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"}"#])
        let door = try door(fetch)
        door.agree()
        await fetch.hold()
        let sending = try #require(door.send("person@example.test"))
        #expect(door.busy)
        #expect(door.send("other@example.test") == nil)
        #expect(door.enter("123456") == nil)
        #expect(door.another() == nil)
        door.back()
        door.agree()
        #expect(door.step == .mail)
        #expect(door.mail == "person@example.test")
        try await fetch.until(1)
        #expect(await fetch.calls.count == 1)
        await fetch.release()
        await sending.value
        await fetch.hold()
        let entering = try #require(door.enter("123456"))
        #expect(door.busy)
        #expect(door.enter("654321") == nil)
        #expect(door.another() == nil)
        #expect(door.send("other@example.test") == nil)
        door.back()
        door.agree()
        #expect(door.step == .code)
        try await fetch.until(2)
        #expect(await fetch.calls.count == 2)
        await fetch.release()
        await entering.value
        #expect(door.step == .done)
    }

    @Test func sendingProblems() async throws
    {
        let statuses: [(Int, Door.Problem)] = [(400, .mail), (429, .wait), (401, .down), (426, .down), (500, .down), (307, .down)]
        for (status, problem) in statuses {
            let fetch = ServerFetch([#"{"why":"private detail"}"#], status: status)
            let door = try door(fetch)
            door.agree()
            try await finish(door.send("made-up typed words"))
            #expect(door.step == .mail)
            #expect(door.problem == problem)
            #expect(!door.busy)
            #expect(!String(reflecting: door.problem).contains("made-up typed words"))
        }
    }

    @Test func signingInProblemsAndBackClearsThem() async throws
    {
        let statuses: [(Int, Door.Problem)] = [(400, .down), (401, .code), (426, .old), (429, .wait), (500, .down), (307, .down)]
        for (status, problem) in statuses {
            let fetch: Fetcher = { request in
                Reply(status: request.url?.path == "/v1/code" ? 200 : status, body: Data("{}".utf8))
            }
            let server = try #require(Server("https://force.example", fetch: fetch))
            var saved = false
            let door = Door(server) { _ in saved = true; return true }
            door.agree()
            try await finish(door.send("person@example.test"))
            try await finish(door.enter("123456"))
            #expect(door.step == .code)
            #expect(door.problem == problem)
            #expect(!door.busy)
            #expect(!saved)
            door.back()
            #expect(door.step == .mail)
            #expect(door.mail == "person@example.test")
            #expect(door.problem == nil)
        }
    }

    @Test func malformedAndOfflineAreDown() async throws
    {
        for fetch in [
            { @Sendable (_: URLRequest) async throws -> Reply in Reply(status: 200, body: Data("bad body".utf8)) },
            { @Sendable (_: URLRequest) async throws -> Reply in throw URLError(.timedOut) },
            { @Sendable (_: URLRequest) async throws -> Reply in throw NSError(domain: "private input", code: 1) },
        ] {
            let door = Door(try #require(Server("https://force.example", fetch: fetch))) { _ in true }
            door.agree()
            try await finish(door.send("person@example.test"))
            #expect(door.problem == .down)
            #expect(!door.busy)
        }
    }

    @Test func resendingKeepsTheCodeStepAndClearsItsProblem() async throws
    {
        let fetch: Fetcher = { request in
            Reply(status: request.url?.path == "/v1/session" ? 401 : 200, body: Data("{}".utf8))
        }
        let server = try #require(Server("https://force.example", fetch: fetch))
        let door = Door(server) { _ in true }
        door.agree()
        try await finish(door.send("person@example.test"))
        try await finish(door.enter("123456"))
        #expect(door.problem == .code)
        let sending = door.another()
        #expect(door.busy)
        #expect(door.problem == nil)
        #expect(door.another() == nil)
        try await finish(sending)
        #expect(door.step == .code)
        #expect(door.problem == nil)
    }

    @Test func aSignInWhoseScreenHasGoneStillSaves() async throws
    {
        let fetch = ServerFetch(["{}", #"{"token":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"}"#])
        var saved = false
        var door: Door? = try door(fetch) { _ in saved = true; return true }
        door?.agree()
        try await finish(door?.send("person@example.test"))
        await fetch.hold()
        let entering = try #require(door?.enter("123456"))
        try await fetch.until(2)
        door = nil
        await fetch.release()
        await entering.value
        #expect(saved)
    }

    @Test func aTokenThatCouldNotBeKeptIsSignedOutBestEffort() async throws
    {
        for status in [200, 401, 500] {
            let fetch = ServerFetch(["{}", #"{"token":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"}"#])
            let sending: Fetcher = { request in
                if request.url?.path == "/v1/leave" {
                    return Reply(status: status, body: Data())
                }
                return try await fetch.fetch(request)
            }
            let server = try #require(Server("https://force.example", fetch: sending))
            var saves = 0
            let door = Door(server) { _ in saves += 1; return false }
            door.agree()
            try await finish(door.send("person@example.test"))
            try await finish(door.enter("123456"))
            #expect(door.step == .code)
            #expect(door.problem == .save)
            #expect(!door.busy)
            #expect(saves == 1)
        }
        let fetch = ServerFetch(["{}", #"{"token":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"}"#, "{}"])
        let door = try door(fetch) { _ in false }
        door.agree()
        try await finish(door.send("person@example.test"))
        try await finish(door.enter("123456"))
        let leave = try #require(await fetch.calls.last)
        #expect(leave.url?.path == "/v1/leave")
        #expect(leave.value(forHTTPHeaderField: "authorization") == "Bearer AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA")
    }

    @Test func theProblemWordsAreInOnePlace()
    {
        let expected: [Door.Problem: String] = [
            .mail: "That doesn't look like an email address.",
            .wait: "Wait a while, then try again.",
            .code: "That code didn't work. Check it, or send another.",
            .old: "Update Force Engine to sign in.",
            .down: "Couldn't reach Force's server.",
            .save: "Couldn't save the sign-in.",
        ]
        for problem in Door.Problem.allCases {
            #expect(problem.words == expected[problem])
        }
    }
}
