import Foundation
import Security
import ScritaCore

enum KeychainStore {
    private static let service = "com.liueggy.scrita.apikeys"
    private static let fallbackDefaultsKey = "com.liueggy.scrita.apikeys.localFallback"

    static func save(apiKey: String, for providerId: UUID) {
        let clean = AIKeySanitizer.cleanKey(apiKey)
        let account = providerId.uuidString
        delete(for: providerId)
        guard !clean.isEmpty, let data = clean.data(using: .utf8) else { return }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: data
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess {
            saveFallback(clean, for: account)
            AppLogger.log(
                category: .system,
                level: .warning,
                title: "Keychain 写入受限 (OSStatus \(status))",
                detail: "自签证书可能缺少 Keychain 权限，已自动切换至应用沙盒本地回退存储。"
            )
        }
    }

    static func load(for providerId: UUID) -> String {
        let account = providerId.uuidString
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
           let data = result as? Data,
           let key = String(data: data, encoding: .utf8) {
            return AIKeySanitizer.cleanKey(key)
        }
        if let fallback = loadFallbackDict()[account] {
            return AIKeySanitizer.cleanKey(fallback)
        }
        return ""
    }

    static func delete(for providerId: UUID) {
        let account = providerId.uuidString
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var dict = loadFallbackDict()
        if dict.removeValue(forKey: account) != nil {
            UserDefaults.standard.set(dict, forKey: fallbackDefaultsKey)
        }
    }

    static func hasKey(for providerId: UUID) -> Bool {
        !load(for: providerId).isEmpty
    }

    static func maskedKey(for providerId: UUID) -> String {
        AIKeySanitizer.maskKey(load(for: providerId))
    }

    private static func loadFallbackDict() -> [String: String] {
        UserDefaults.standard.dictionary(forKey: fallbackDefaultsKey) as? [String: String] ?? [:]
    }

    private static func saveFallback(_ value: String, for account: String) {
        var dict = loadFallbackDict()
        dict[account] = value
        UserDefaults.standard.set(dict, forKey: fallbackDefaultsKey)
    }
}
