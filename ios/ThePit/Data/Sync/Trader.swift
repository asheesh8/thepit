import Foundation

/// The signed-in trader, and a way to ask the server for their things. Renews the sign-in by itself.
struct Trader {
    let id: UUID
    let send: (String, String, Data?, String?) async throws -> Data

    /// `path` is relative to the server, such as "rest/v1/strategies?select=id".
    func ask(_ path: String, method: String = "GET", json: Data? = nil, prefer: String? = nil) async throws -> Data {
        try await send(path, method, json, prefer)
    }
}

/// Something else that travels with the journal.
@MainActor protocol Companion: AnyObject {
    /// At the start of every sync, before the journal goes. The journal goes even if this throws.
    func sync(_ trader: Trader) async throws
    /// "Delete everything" while signed in. Throwing stops it, and then nothing on the phone is deleted.
    func erase(_ trader: Trader) async throws
    /// True: everything on the phone is deleted. False: only the account is gone, so the phone keeps its own.
    func forget(phoneToo: Bool)
}
