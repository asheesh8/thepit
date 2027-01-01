import Foundation

// Stands in until the sign-in branch has these.
struct Trader {
    let id: UUID
    let send: (String, String, Data?, String?) async throws -> Data
    func ask(_ path: String, method: String = "GET", json: Data? = nil, prefer: String? = nil) async throws -> Data { try await send(path, method, json, prefer) }
}
@MainActor protocol Companion: AnyObject {
    func sync(_ trader: Trader) async throws
    func erase(_ trader: Trader) async throws
    func forget(phoneToo: Bool)
}
