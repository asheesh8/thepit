import XCTest

@testable import ThePit

/// What may interrupt the trader has to survive a restart, also one where the iPhone wasn't unlocked yet.
@MainActor
final class AlertsTests: XCTestCase {
    private var folder = URL.temporaryDirectory
    private var file: URL { folder.appending(path: "alerts.json") }

    override func setUp() async throws {
        folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    }

    override func tearDown() async throws {
        try FileManager.default.removeItem(at: folder)
    }

    func testChoicesAreKept() {
        makeAlerts().set { $0.groups = true }
        XCTAssertTrue(makeAlerts().choices.groups)
    }

    func testChoicesThatCannotBeReadAreNeverWrittenOver() async throws {
        makeAlerts().set { $0.close = true }
        try setReadable(false)
        let alerts = makeAlerts()
        XCTAssertFalse(alerts.choices.close)
        alerts.set { $0.calls = false }

        try setReadable(true)
        XCTAssertTrue(makeAlerts().choices.close)
        XCTAssertTrue(makeAlerts().choices.calls)
    }

    func testErasingBringsBackTheFirstChoices() throws {
        let alerts = makeAlerts()
        alerts.set { $0.close = true }
        alerts.erase()
        XCTAssertEqual(alerts.choices, Alerts.Choices())
        XCTAssertEqual(makeAlerts().choices, Alerts.Choices())
    }

    private func makeAlerts() -> Alerts {
        let store = CheckInStore(
            file: folder.appending(path: "check-ins.json"),
            defaults: UserDefaults(suiteName: "alerts-tests")!
        )
        let ledger = Ledger(file: folder.appending(path: "ledger.json"))
        let signedOut = Secrets(read: { nil }, save: { _ in true })
        let account = folder.appending(path: "account.json")
        let sync = Sync(server: nil, file: account, secrets: signedOut, store: store, ledger: ledger)
        return Alerts(sync: sync, file: file, center: nil)
    }

    private func setReadable(_ isReadable: Bool) throws {
        let permissions = isReadable ? 0o600 : 0o000
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path)
    }
}
