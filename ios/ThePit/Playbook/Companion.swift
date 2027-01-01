import Foundation

// Stands in until the sign-in branch has these.
struct Trader { let id: UUID; func ask(_ path: String, method: String = "GET", json: Data? = nil, prefer: String? = nil) async throws -> Data { Data() } }
@MainActor protocol Companion: AnyObject {
    func sync(_ trader: Trader) async throws
    func erase(_ trader: Trader) async throws
    func forget(phoneToo: Bool)
}
extension Sync { var trader: Trader? { nil } }
