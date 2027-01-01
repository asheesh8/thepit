import XCTest
@testable import ThePit

/// Two ways back: a copy of the journal from before an update, and an account removed by mistake.
final class SafeUpdateTests: XCTestCase {
    private var folder = URL.temporaryDirectory
    private var file: URL { folder.appending(path: "ledger.json") }
    private func copy(before build: String) -> URL { folder.appending(path: "ledger.before-\(build).json") }

    override func setUp() {
        folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func ledgerWithAnAccount() -> (Ledger, PropAccount) {
        let ledger = Ledger(file: file, build: "3")
        let account = PropAccount(name: "Apex 50K", told: 1_250)
        ledger.change { $0.accounts = [account] }
        return (ledger, account)
    }

    func testAnUpdateKeepsTheJournalAsItFoundIt() throws {
        _ = ledgerWithAnAccount()
        let old = try Data(contentsOf: file)

        let updated = Ledger(file: file, build: "4")
        updated.change { $0.accounts = [] }
        XCTAssertEqual(try Data(contentsOf: copy(before: "4")), old)

        // Opening the same build again must not write over the copy.
        _ = Ledger(file: file, build: "4")
        XCTAssertEqual(try Data(contentsOf: copy(before: "4")), old)
    }

    func testDeletingEverythingDeletesTheCopiesToo() {
        _ = ledgerWithAnAccount()
        let updated = Ledger(file: file, build: "4")
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy(before: "4").path))
        updated.erase()
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy(before: "4").path))
    }

    func testARemovedAccountComesBackWithItsTradesAndDollars() {
        let (ledger, account) = ledgerWithAnAccount()
        ledger.add(Trade(result: -50, account: account.id), promise: nil)
        ledger.remove(account: account.id)
        XCTAssertTrue(ledger.book.accounts.isEmpty)
        XCTAssertEqual(ledger.book.trades.count, 1)

        // Also after closing the app.
        let reopened = Ledger(file: file, build: "3")
        reopened.open()
        reopened.bringBackAccount()
        XCTAssertEqual(reopened.book.accounts.map(\.id), [account.id])
        XCTAssertEqual(reopened.book.accounts.first?.room(on: TradingDay()), 1_200)
        XCTAssertNil(reopened.returnableAccount)
    }

    func testARemovedAccountIsForgottenNextSession() {
        let (ledger, account) = ledgerWithAnAccount()
        ledger.remove(account: account.id)
        ledger.open(TradingDay(Date.now.addingTimeInterval(4 * 24 * 3600)))
        XCTAssertNil(ledger.book.removedAccount)
    }

    func testAnAccountWithTheSameNameIsNotDoubled() {
        let (ledger, account) = ledgerWithAnAccount()
        ledger.remove(account: account.id)
        ledger.change { $0.accounts = [PropAccount(name: "Apex 50K", told: 900)] }
        ledger.bringBackAccount()
        XCTAssertEqual(ledger.book.accounts.count, 1)
    }
}
