@testable import ForceEngine
import Foundation
import Testing

struct PaidTests
{
    static let body = #"{"free":false,"buyer":"294EC064-596F-441F-8806-F56EC8AE5402","until":1790000000000,"month":63,"pack":40,"sizes":{"month":100,"pack":50}}"#

    @Test func statusAndPurchaseRequests() async throws
    {
        let fetch = ServerFetch([Self.body, #"{"free":true}"#])
        let server = try #require(Server("https://force.example", fetch: fetch.fetch))
        let paid = try await server.paid("made-up-token")
        #expect(!paid.free)
        #expect(paid.buyer != nil)
        #expect(paid.until == 1790000000000)
        #expect(paid.month == 63 && paid.pack == 40)
        #expect(paid.monthSize == 100 && paid.packSize == 50)
        #expect(try await server.paid("made-up-token", Till.Purchase(.pack, "123")).free)
        let calls = await fetch.calls
        try #require(calls.count == 2)
        for call in calls {
            #expect(call.url?.path == "/v1/paid")
            #expect(call.httpMethod == "POST")
            #expect(call.value(forHTTPHeaderField: "authorization") != nil)
        }
        let empty = try JSONSerialization.jsonObject(with: #require(calls[0].httpBody)) as? [String: String]
        #expect(empty?.isEmpty == true)
        let purchase = try JSONSerialization.jsonObject(with: #require(calls[1].httpBody)) as? [String: String]
        #expect(purchase == ["product": "pack", "purchase": "123"])
    }

    @Test func eachPaidFailureIsDistinctAndPrivate() async throws
    {
        for (status, why) in [(401, "out"), (403, "other"), (409, "none"), (410, "over"), (429, "wait"),
                              (500, "down"), (599, "down"), (400, "bad"), (402, "bad"), (302, "bad"), (204, "bad")] {
            let fetch = ServerFetch([#"{"why":"private provider text"}"#], status: status)
            let server = try #require(Server("https://force.example", fetch: fetch.fetch))
            await #expect(throws: ModelError(why, server: true)) { try await server.paid("made-up-token") }
        }
        for (error, why) in [(URLError(.timedOut), "timeout"), (URLError(.cancelled), "timeout"),
                             (URLError(.notConnectedToInternet), "down")] {
            let fetch: Fetcher = { _ in throw error }
            let server = try #require(Server("https://force.example", fetch: fetch))
            await #expect(throws: ModelError(why, server: true)) { try await server.paid("made-up-token") }
        }
    }

    @Test func strictKindsAndEveryRequiredPart() async throws
    {
        var bodies = ["{}", "[]", "null", "true", "not JSON", #"{"free":1}"#, #"{"free":"true"}"#,
                      #"{"free":null}"#, #"{"free":false}"#]
        let original = try #require(JSONSerialization.jsonObject(with: Data(Self.body.utf8)) as? [String: Any])
        for key in original.keys {
            var changed = original
            changed.removeValue(forKey: key)
            bodies.append(String(decoding: try JSONSerialization.data(withJSONObject: changed), as: UTF8.self))
        }
        for key in ["until", "month", "pack"] {
            for invalid in [true, false, -1, 1.5, "1", [], [:], NSNull(), 1e30] as [Any] {
                if key == "until", invalid is NSNull {
                    continue
                }
                var changed = original
                changed[key] = invalid
                bodies.append(String(decoding: try JSONSerialization.data(withJSONObject: changed), as: UTF8.self))
            }
        }
        for key in ["month", "pack"] {
            for invalid in [true, -1, 1.5, "50", NSNull()] as [Any] {
                var changed = original
                var sizes: [String: Any] = ["month": 100, "pack": 50]
                sizes[key] = invalid
                changed["sizes"] = sizes
                bodies.append(String(decoding: try JSONSerialization.data(withJSONObject: changed), as: UTF8.self))
            }
            var changed = original
            changed["sizes"] = [key: 0]
            bodies.append(String(decoding: try JSONSerialization.data(withJSONObject: changed), as: UTF8.self))
        }
        for invalid in ["", "buyer", "294EC064596F441F8806F56EC8AE5402", true, 3, NSNull()] as [Any] {
            var changed = original
            changed["buyer"] = invalid
            bodies.append(String(decoding: try JSONSerialization.data(withJSONObject: changed), as: UTF8.self))
        }
        for body in bodies {
            let fetch = ServerFetch([body])
            let server = try #require(Server("https://force.example", fetch: fetch.fetch))
            await #expect(throws: ModelError("bad", server: true)) { try await server.paid("made-up-token") }
        }
        for body in [#"{"free":true}"#, #"{"free":true,"buyer":false}"#,
                     #"{"free":false,"buyer":"294EC064-596F-441F-8806-F56EC8AE5402","until":null,"month":0,"pack":0,"sizes":{"month":0,"pack":0}}"#,
                     Self.body.replacingOccurrences(of: "63", with: "63.0")] {
            let fetch = ServerFetch([body])
            let server = try #require(Server("https://force.example", fetch: fetch.fetch))
            _ = try await server.paid("made-up-token")
        }
    }

    @Test func payStopsBeforeTheSecondModelAndHasItsOwnNote() async throws
    {
        let fetch = ServerFetch(["ignored"], status: 402)
        let server = try #require(Server("https://force.example", fetch: fetch.fetch))
        let record = EngineRecord(today: "2026-12-25", habits: [
            EngineHabit(id: "a", name: "Floss", marks: String(repeating: "x", count: 32) + "ooo"),
        ])
        let answer = await Engine.line(record, models: server.models("made-up-token"))
        #expect(answer.why == "server: pay")
        #expect(await fetch.calls.count == 1)
        #expect(Notes.words(.line, why: answer.why) == "From your record. You have no asks left. See Settings.")
        #expect(Notes.words(.talk, why: answer.why) == "No answer. You have no asks left. See Settings.")
    }
}
