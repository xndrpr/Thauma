import Foundation
import Security

/// API keys live only in the user's login keychain (generic passwords), never in files or defaults.
public enum Keychain {
    static let service = "app.thauma.Thauma"

    public enum Failure: LocalizedError {
        case status(OSStatus)
        public var errorDescription: String? {
            if case let .status(s) = self {
                return (SecCopyErrorMessageString(s, nil) as String?) ?? "Keychain error \(s)"
            }
            return nil
        }
    }

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    public static func read(_ account: String) -> String? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func write(_ value: String, for account: String) throws {
        let data = Data(value.utf8)
        let status = SecItemUpdate(query(account) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var q = query(account)
            q[kSecValueData as String] = data
            q[kSecAttrLabel as String] = "Thauma API key (\(account))"
            let add = SecItemAdd(q as CFDictionary, nil)
            guard add == errSecSuccess else { throw Failure.status(add) }
        } else if status != errSecSuccess {
            throw Failure.status(status)
        }
    }

    public static func delete(_ account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }
}
