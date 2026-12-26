import ForceCore
import ForceEngine
import Foundation
import Security

enum Keys
{
    private static func query(_ key: Settings.ModelKey) -> [String: Any]
    {
        [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.clupai.force.engine",
            kSecAttrAccount as String: key.rawValue,
            kSecAttrSynchronizable as String: false]
    }

    static func has(_ key: Settings.ModelKey) -> Bool
    {
        SecItemCopyMatching(query(key) as CFDictionary, nil) == errSecSuccess
    }

    static func read(_ key: Settings.ModelKey) -> String?
    {
        var query = query(key)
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
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            return false
        }
        let attributes: [String: Any] = [kSecValueData as String: Data(text.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let query = query(key)
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            return SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }

    static func remove(_ key: Settings.ModelKey)
    {
        SecItemDelete(query(key) as CFDictionary)
    }

    static var any: Bool {
        has(.claude) || has(.gpt)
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
        return models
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
