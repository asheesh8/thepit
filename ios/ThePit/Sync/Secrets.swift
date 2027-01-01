import Foundation
import Security

/// Where the sign-in is kept. The password itself is never kept.
struct Secrets {
    var read: () -> Server.Session?
    /// Nil takes it out. False when it couldn’t be written.
    var save: (Server.Session?) -> Bool

    @discardableResult func write(_ session: Server.Session?) -> Bool { save(session) }

    static let keychain: Secrets = {
        let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "account", kSecAttrAccount: "session"]
        return Secrets {
            var found: CFTypeRef?
            guard SecItemCopyMatching(item.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
            return try? JSONDecoder().decode(Server.Session.self, from: data)
        } save: { session in
            SecItemDelete(item as CFDictionary)
            guard let session, let data = try? JSONEncoder().encode(session) else { return true }
            // Stays on this iPhone, and is left out of backups.
            let new = item.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 }
            return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
        }
    }()
}
