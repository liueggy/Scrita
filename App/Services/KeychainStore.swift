import Foundation
import Security

enum KeychainStore {
    private static let service = "com.liueggy.scrita.apikeys"

    static func save(apiKey: String, for providerId: UUID) {
        let account = providerId.uuidString
        delete(for: providerId)
        guard !apiKey.isEmpty, let data = apiKey.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func load(for providerId: UUID) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: providerId.uuidString,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let key = String(data: data, encoding: .utf8) else {
            return ""
        }
        return key
    }

    static func delete(for providerId: UUID) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: providerId.uuidString
        ]
        SecItemDelete(query as CFDictionary)
    }

    static func maskedKey(for providerId: UUID) -> String {
        let raw = load(for: providerId)
        guard !raw.isEmpty else { return "未设置" }
        if raw.count <= 8 { return "••••" }
        return "\(raw.prefix(4))••••\(raw.suffix(4))"
    }
}
