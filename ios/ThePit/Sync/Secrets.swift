import Foundation
import Security

/// Where the sign-in is kept. The password itself is never kept.
struct Secrets {
    var read: () -> Server.Session?
    /// Nil takes it out. False when it couldn’t be written.
    var save: (Server.Session?) -> Bool

    @discardableResult func write(_ session: Server.Session?) -> Bool { save(session) }

    static let keychain: Secrets = {
        let item = Keychain(name: "session")
        return Secrets {
            item.read()
        } save: {
            item.write($0)
        }
    }()
}

/// One thing in the iPhone's keychain.
struct Keychain {
    var name: String
    private var item: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "account", kSecAttrAccount: name]
    }

    func read<T: Decodable>() -> T? {
        var found: CFTypeRef?
        guard SecItemCopyMatching(item.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess,
            let data = found as? Data
        else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    /// Nil takes it out. False when it couldn’t be written.
    @discardableResult func write<T: Encodable>(_ thing: T?) -> Bool {
        SecItemDelete(item as CFDictionary)
        guard let thing, let data = try? JSONEncoder().encode(thing) else { return true }
        // Stays on this iPhone, and is left out of backups.
        let new = item.merging([
            kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { $1 }
        return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
    }
}
