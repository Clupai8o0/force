import Foundation
import CoreFoundation

public struct Server: Sendable
{
    public static let terms = 2
    private let address: URL
    private let fetch: Fetcher

    public init?(_ text: String, fetch: @escaping Fetcher = Models.web)
    {
        guard let parts = URLComponents(string: text), let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil,
              parts.port == nil || (1...65535).contains(parts.port ?? 0),
              parts.scheme?.lowercased() == "https" || (parts.scheme?.lowercased() == "http" && host == "127.0.0.1"),
              let address = parts.url else {
            return nil
        }
        self.address = address
        self.fetch = fetch
    }

    private func call<Value: Sendable>(_ path: String, body: [String: Any], token: String? = nil,
                      read: @escaping @Sendable ([String: Any]) throws -> Value) async throws -> Value
    {
        var headers = ["content-type": "application/json"]
        if let token {
            headers["authorization"] = "Bearer \(token)"
        }
        let request: URLRequest
        do {
            request = try Models.request(address.appendingPathComponent("v1/" + path).absoluteString, headers, body, 60)
        } catch {
            throw ModelError("bad", server: true)
        }
        return try await Models.send(request, fetch, 60000, server: true, statusWhy: { status in
            switch (path, status) {
            case ("code", 400): return "mail"
            case ("code", 429), ("session", 429): return "wait"
            case ("session", 401): return "code"
            case ("session", 426): return "old"
            case (_, 401) where path != "code": return "out"
            case ("ask", 402): return "pay"
            case ("ask", 429): return "day"
            case ("paid", 403): return "other"
            case ("paid", 409): return "none"
            case ("paid", 410): return "over"
            case ("paid", 429): return "wait"
            case (_, 500...): return "down"
            default: return "bad"
            }
        }) { data in
            if path == "leave" || path == "forget" {
                return try read([:])
            }
            let object: [String: Any]
            do {
                object = try Models.object(data)
            } catch {
                throw ModelError("bad", server: true)
            }
            return try read(object)
        }
    }

    public func code(_ mail: String) async throws
    {
        _ = try await call("code", body: ["mail": mail]) { _ in "" }
    }

    public func session(_ mail: String, _ code: String) async throws -> String
    {
        try await call("session", body: ["mail": mail, "code": code, "terms": Self.terms]) { answer in
            guard let token = answer["token"] as? String, token.utf8.count == 43,
                  let bytes = Data(base64Encoded: token.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/") + "="),
                  bytes.count == 32,
                  String(bytes.base64EncodedString().dropLast()).replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_") == token else {
                throw ModelError("bad", server: true)
            }
            return token
        }
    }

    private func end(_ path: String, _ token: String) async -> Bool
    {
        do {
            _ = try await call(path, body: [:], token: token) { _ in "" }
            return true
        } catch {
            return (error as? ModelError) == ModelError("out", server: true)
        }
    }

    public func leave(_ token: String) async -> Bool
    {
        await end("leave", token)
    }

    public func forget(_ token: String) async -> Bool
    {
        await end("forget", token)
    }

    public struct Paid: Equatable, Sendable
    {
        public let free: Bool
        public let buyer: UUID?
        public let until: Int?
        public let month: Int
        public let pack: Int
        public let monthSize: Int
        public let packSize: Int

        public init(free: Bool, buyer: UUID? = nil, until: Int? = nil, month: Int = 0,
                    pack: Int = 0, monthSize: Int = 0, packSize: Int = 0)
        {
            self.free = free
            self.buyer = buyer
            self.until = until
            self.month = month
            self.pack = pack
            self.monthSize = monthSize
            self.packSize = packSize
        }
    }

    private static func whole(_ value: Any?) throws -> Int
    {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              number.doubleValue.isFinite, number.doubleValue >= 0,
              let whole = Int(exactly: number.doubleValue) else {
            throw ModelError("bad", server: true)
        }
        return whole
    }

    public func paid(_ token: String, _ purchase: Till.Purchase? = nil) async throws -> Paid
    {
        let body: [String: Any] = purchase.map { ["product": $0.product.rawValue, "purchase": $0.number] } ?? [:]
        return try await call("paid", body: body, token: token) { answer in
            guard let free = answer["free"] as? NSNumber, CFGetTypeID(free) == CFBooleanGetTypeID() else {
                throw ModelError("bad", server: true)
            }
            if free.boolValue {
                return Paid(free: true)
            }
            guard let text = answer["buyer"] as? String, let buyer = UUID(uuidString: text),
                  let sizes = answer["sizes"] as? [String: Any], let end = answer["until"] else {
                throw ModelError("bad", server: true)
            }
            return try Paid(free: false, buyer: buyer, until: end is NSNull ? nil : Self.whole(end),
                month: Self.whole(answer["month"]), pack: Self.whole(answer["pack"]),
                monthSize: Self.whole(sizes["month"]), packSize: Self.whole(sizes["pack"]))
        }
    }

    public func models(_ token: String) -> [EngineModel]
    {
        ["claude", "gpt"].map { name in
            EngineModel(name: name, server: true) { _, user in
                try await call("ask", body: ["by": name, "message": user], token: token) { answer in
                    if let why = answer["why"] {
                        // A word that is not one of these says nothing about a model. The answer can't be read.
                        guard let why = why as? String, Engine.wrongs.contains(why) else {
                            throw ModelError("bad", server: true)
                        }
                        throw ModelError(why)
                    }
                    guard let text = answer["text"] as? String, !EngineText.trim(text).isEmpty else {
                        throw ModelError("bad", server: true)
                    }
                    return EngineText.trim(text)
                }
            }
        }
    }
}
