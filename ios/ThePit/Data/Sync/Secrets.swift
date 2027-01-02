import Foundation

/// Where the sign-in is kept. The password itself is never kept.
struct Secrets {
    var read: () -> Server.Session?
    /// Nil takes it out. False when it couldn’t be written.
    var save: (Server.Session?) -> Bool

    @discardableResult func write(_ session: Server.Session?) -> Bool { save(session) }
}
