import Foundation
import Testing
@testable import ThePit

// Checks for what the server says no to, shared by the tests of Community Needs and of profiles.

/// The database refused with this status.
@MainActor func expectStatus(_ status: Int, _ work: () async throws -> Void) async {
    do {
        try await work()
        Issue.record("It was allowed")
    } catch Server.Failure.broken(let found, _) {
        #expect(found == status)
    } catch {
        Issue.record("\(error), not \(status)")
    }
}

/// What the database answered to a request that the app would never make. Nil for a visitor who isn't signed in.
@MainActor func rawAnswer(
    _ path: String,
    _ body: Any?,
    as person: FloorTests.Member?,
    method: String = "POST"
) async throws -> String {
    let data = try await Person.call("rest/v1/\(path)", body, person?.trader.access, method: method)
    return String(decoding: data, as: UTF8.self)
}

/// Postgres's code for "permission denied", or for a row that its rules don't let through.
let notAllowed = "42501"
/// Postgres's code for a row that breaks one of its table's checks.
let breaksACheck = "23514"

/// The newer schema also limits how fast anyone can post.
let hasNewerSchema = ProcessInfo.processInfo.environment["NEWER"] == "yes"
