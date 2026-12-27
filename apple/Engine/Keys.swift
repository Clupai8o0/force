import ForceCore
import ForceEngine
import Foundation
import Observation
import Security

enum Keys
{
    @Observable final class Account
    {
        var busy = false
        /// Whether what is ending is the account, not only this phone's sign-in.
        var deleting = false
        var failed = false
    }

    private static let serverText = Bundle.main.object(forInfoDictionaryKey: "ForceServer") as? String ?? ""
    static let server = Server(serverText)
    static let signedInChanged = Notification.Name("ForceEngineSignIn")
    static let account = Account()
    private static var signingIn = 0
    private static var generation = 0

    private static func query(_ account: String) -> [String: Any]
    {
        [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.clupai.force.engine" + (account == "server" ? "." + serverText : ""),
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false]
    }

    static func has(_ key: Settings.ModelKey) -> Bool
    {
        SecItemCopyMatching(query(key.rawValue) as CFDictionary, nil) == errSecSuccess
    }

    private static func saved(_ account: String) -> Bool
    {
        // A phone that is locked cannot say whether a saved key is there. Keep the server shut then.
        SecItemCopyMatching(query(account) as CFDictionary, nil) != errSecItemNotFound
    }

    static func read(_ key: Settings.ModelKey) -> String?
    {
        read(key.rawValue)
    }

    private static func read(_ account: String) -> String?
    {
        var query = query(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ text: String, for key: Settings.ModelKey) -> Bool
    {
        let saved = save(text, account: key.rawValue)
        if saved {
            generation += 1
        }
        return saved
    }

    private static func save(_ text: String, account: String) -> Bool
    {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            return false
        }
        let attributes: [String: Any] = [kSecValueData as String: Data(text.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let query = query(account)
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            return SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }

    static func remove(_ key: Settings.ModelKey)
    {
        SecItemDelete(query(key.rawValue) as CFDictionary)
        generation += 1
    }

    static var signedIn: Bool {
        server != nil && SecItemCopyMatching(query("server") as CFDictionary, nil) == errSecSuccess
    }

    static var own: Bool {
        has(.claude) || has(.gpt)
    }

    private static var savedKey: Bool {
        saved(Settings.ModelKey.claude.rawValue) || saved(Settings.ModelKey.gpt.rawValue)
    }

    static func beginSignIn() -> Int
    {
        signingIn += 1
        return signingIn
    }

    static func signIn(_ token: String, attempt: Int, desk: Desk) -> Bool
    {
        let old = read("server")
        // An older screen's answer must not replace a sign-in the person asked for since.
        guard attempt == signingIn, save(token, account: "server") else {
            return false
        }
        generation += 1
        account.failed = false
        desk.forget(account: true)
        NotificationCenter.default.post(name: signedInChanged, object: nil)
        if let old, old != token, let server {
            Task { _ = await server.leave(old) }
        }
        return true
    }

    static func signOut(_ deleting: Bool, desk: Desk) async -> Bool?
    {
        guard !account.busy else {
            return nil
        }
        account.busy = true
        account.deleting = deleting
        account.failed = false
        defer { account.busy = false }
        signingIn += 1
        let attempt = signingIn
        guard let server, let token = read("server") else {
            account.failed = true
            return false
        }
        let ended = if deleting { await server.forget(token) } else { await server.leave(token) }
        // A sign-in that finished while this request was away belongs to another session.
        guard attempt == signingIn || read("server") == token else {
            return nil
        }
        guard ended else {
            account.failed = true
            return false
        }
        let status = SecItemDelete(query("server") as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            account.failed = true
            return false
        }
        generation += 1
        desk.forget(account: true)
        NotificationCenter.default.post(name: signedInChanged, object: nil)
        return true
    }

    static var any: Bool {
        own || signedIn
    }

    static func models() -> [EngineModel]
    {
        var models: [EngineModel] = []
        if let key = read(.claude) {
            if let name = ModelNames.read(.claude) {
                models.append(Models.claude(key: key, model: name))
            } else {
                models.append(Models.claude(key: key))
            }
        }
        if let key = read(.gpt) {
            if let name = ModelNames.read(.gpt) {
                models.append(Models.gpt(key: key, model: name))
            } else {
                models.append(Models.gpt(key: key))
            }
        }
        if !models.isEmpty || savedKey {
            return models
        }
        if let server, let token = read("server") {
            let version = generation
            return server.models(token).map { model in
                EngineModel(name: model.name, server: true) { system, user in
                    let current = await MainActor.run { generation == version }
                    guard current else {
                        withUnsafeCurrentTask { $0?.cancel() }
                        throw ModelError("timeout", server: true)
                    }
                    return try await model.ask(system, user)
                }
            }
        }
        return []
    }
}

enum ModelNames
{
    static func read(_ key: Settings.ModelKey) -> String?
    {
        UserDefaults.standard.string(forKey: "model." + key.rawValue)
    }

    static func save(_ text: String, for key: Settings.ModelKey, desk: Desk) -> String
    {
        let name = Settings.modelName(text)
        let old = read(key) ?? ""
        if name.isEmpty {
            UserDefaults.standard.removeObject(forKey: "model." + key.rawValue)
        } else {
            UserDefaults.standard.set(name, forKey: "model." + key.rawValue)
        }
        if name != old {
            desk.forget()
        }
        return read(key) ?? ""
    }
}
