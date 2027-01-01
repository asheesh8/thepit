import XCTest
@testable import ThePit

/// What happens to saved entries when iOS starts the app before the iPhone has been unlocked.
@MainActor
final class OpeningTests: XCTestCase {
    /// Like the real thing on a locked iPhone: saved values look as if they were never saved.
    private final class LockableDefaults: UserDefaults {
        var isLocked = false

        override func data(forKey key: String) -> Data? {
            isLocked ? nil : super.data(forKey: key)
        }
    }

    private var folder = URL.temporaryDirectory
    private var file: URL { folder.appending(path: "ledger.json") }
    private var checkInsFile: URL { folder.appending(path: "check-ins.json") }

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
        Store(file: checkInsFile, defaults: defaults).sign(signed)
        let trade = saveOneTrade()

        defaults.isLocked = true
        try setReadable(false)
        let opening = Opening(
            isUnlocked: { !defaults.isLocked },
            make: { self.makePit(defaults: defaults, ledger: Ledger(file: self.file)) }
        )
        opening.open()
        XCTAssertNil(opening.pit)
        XCTAssertTrue(opening.isWaiting)

        defaults.isLocked = false
        try setReadable(true)
        opening.open()
        let pit = try XCTUnwrap(opening.pit)
        XCTAssertEqual(pit.store.signed, [signed])
        XCTAssertEqual(pit.ledger.book.trades, [trade])

        // Writing something new keeps what was there.
        pit.ledger.change { $0.doneDay = TradingDay() }
        pit.store.habit = .walk
        XCTAssertEqual(Store(file: checkInsFile, defaults: defaults).signed, [signed])
        XCTAssertEqual(Ledger(file: file).book.trades, [trade])
    }

    func testTheJournalIsOpenedOnlyOnce() {
        var timesMade = 0
        let opening = Opening(
            isUnlocked: { true },
            make: {
                timesMade += 1
                let defaults = UserDefaults(suiteName: "opening")!
                return self.makePit(defaults: defaults, ledger: Ledger(file: nil))
            }
        )
        opening.open()
        opening.open()
        XCTAssertEqual(timesMade, 1)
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

    private func makePit(defaults: UserDefaults, ledger: Ledger) -> Pit {
        let store = Store(file: checkInsFile, defaults: defaults)
        let noSignIn = Secrets(read: { nil }, save: { _ in true })
        let sync = Sync(
            server: nil,
            file: folder.appending(path: "account.json"),
            secrets: noSignIn,
            store: store,
            ledger: ledger
        )
        return Pit(
            store: store,
            ledger: ledger,
            sync: sync,
            playbook: Playbook(file: nil),
            floor: Floor(home: nil),
            boss: PitBoss(file: folder.appending(path: "pit-boss.json"), sync: sync, ledger: ledger)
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
