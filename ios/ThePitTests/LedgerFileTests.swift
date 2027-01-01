import XCTest
@testable import ThePit

/// What happens to saved entries when iOS starts the app before the iPhone has been unlocked.
@MainActor
final class LedgerFileTests: XCTestCase {
    /// Like the real thing on a locked iPhone: saved values look as if they were never saved.
    private final class LockableDefaults: UserDefaults {
        var isLocked = false

        override func data(forKey key: String) -> Data? {
            isLocked ? nil : super.data(forKey: key)
        }
    }

    private var folder = URL.temporaryDirectory
    private var file: URL { folder.appending(path: "ledger.json") }

    override func setUp() async throws {
        folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testStartingOnALockedPhoneKeepsTheLedgerAndTheCheckIns() throws {
        let defaults = try XCTUnwrap(LockableDefaults(suiteName: "opening"))
        defaults.removePersistentDomain(forName: "opening")
        let signed = CheckIn(day: TradingDay().previous, sleep: .under5, signedAt: .now)
        Store(defaults: defaults).sign(signed)
        let trade = saveOneTrade()

        defaults.isLocked = true
        try setReadable(false)
        let launch = Launch(storage: SavedData(probe: file), callTools: .phone) { _ in self.makePit(defaults) }
        XCTAssertNil(launch.pit)

        defaults.isLocked = false
        try setReadable(true)
        launch.buildIfReadable()
        let pit = try XCTUnwrap(launch.pit)
        XCTAssertEqual(pit.store.signed, [signed])
        XCTAssertEqual(pit.ledger.book.trades, [trade])

        // Writing something new keeps what was there.
        pit.ledger.change { $0.doneDay = TradingDay() }
        pit.store.habit = .walk
        XCTAssertEqual(Store(defaults: defaults).signed, [signed])
        XCTAssertEqual(Ledger(file: file).book.trades, [trade])
    }

    func testALedgerThatCannotBeReadIsNeverWrittenOver() throws {
        let trade = saveOneTrade()
        try setReadable(false)
        let ledger = Ledger(file: file)
        ledger.change { $0.doneDay = TradingDay() }
        XCTAssertTrue(ledger.saveFailed)

        try setReadable(true)
        XCTAssertEqual(Ledger(file: file).book.trades, [trade])
    }

    func testAnEmptyLedgerReadsItsFileAgain() throws {
        let trade = saveOneTrade()
        try setReadable(false)
        let ledger = Ledger(file: file)
        XCTAssertTrue(ledger.book.trades.isEmpty)

        try setReadable(true)
        ledger.open()
        XCTAssertEqual(ledger.book.trades, [trade])
    }

    private func makePit(_ defaults: UserDefaults) -> Pit {
        let store = Store(defaults: defaults)
        let ledger = Ledger(file: file)
        let playbook = Playbook(file: folder.appending(path: "playbook.json"))
        let signedOut = Secrets(read: { nil }, save: { _ in true })
        let account = folder.appending(path: "account.json")
        let sync = Sync(server: nil, file: account, secrets: signedOut, store: store, ledger: ledger)
        let floor = Floor(home: nil, defaults: defaults)
        return Pit(
            store: store,
            ledger: ledger,
            sync: sync,
            playbook: playbook,
            floor: floor,
            alertsFile: folder.appending(path: "alerts.json"),
            defaults: defaults
        )
    }

    private func saveOneTrade() -> Trade {
        let trade = Trade(result: -5, market: "MNQ")
        Ledger(file: file).change { $0.trades = [trade] }
        return trade
    }

    private func setReadable(_ isReadable: Bool) throws {
        let permissions = isReadable ? 0o600 : 0o000
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path)
    }
}
