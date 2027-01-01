import Foundation
import Testing
@testable import ThePit

/// The sign-in on an iPhone that can't open its files, and what follows an account to its new name. Needs no server.
@MainActor @Suite struct SignInAndNamesTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private var ledgerFile: URL { folder.appending(path: "ledger.json") }
    private let defaults = UserDefaults(suiteName: UUID().uuidString)!

    /// A folder in the file's place: it is there, and it can't be read.
    private func lock(_ file: URL) throws {
        try FileManager.default.moveItem(at: file, to: hidden(file))
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
    }

    private func unlock(_ file: URL) throws {
        try FileManager.default.removeItem(at: file)
        try FileManager.default.moveItem(at: hidden(file), to: file)
    }

    private func hidden(_ file: URL) -> URL { file.appendingPathExtension("hidden") }

    @Test func aLockedIPhoneStaysSignedIn() async throws {
        var kept: Server.Session?
        let secrets = Secrets(read: { kept }, save: { kept = $0; return true })
        let server = Server(address: URL(string: "http://nowhere.invalid")!, key: "") { request in
            if request.url!.path.contains("token") {
                let user = "{\"id\":\"\(UUID().uuidString)\",\"email\":\"a@b.c\"}"
                let answer = "{\"access_token\":\"a\",\"refresh_token\":\"b\",\"expires_in\":3600,\"user\":\(user)}"
                return (Data(answer.utf8), 200)
            }
            throw URLError(.notConnectedToInternet)
        }
        let accountFile = folder.appending(path: "account.json")
        func open() -> (ledger: Ledger, sync: Sync) {
            let ledger = Ledger(file: ledgerFile)
            let store = Store(defaults: defaults)
            return (ledger, Sync(server: server, file: accountFile, secrets: secrets, store: store, ledger: ledger))
        }
        let (first, signedIn) = open()
        first.add(Trade(result: -100), promise: nil)
        #expect(await signedIn.signIn("a@b.c", password: "x") == nil)

        try lock(accountFile)
        let sync = open().sync
        #expect(sync.isLocked && !sync.isOn)
        #expect(kept != nil, "the sign-in was not thrown away")

        try unlock(accountFile)
        #expect(open().sync.known?.email == "a@b.c")
        #expect(open().sync.isOn)
    }

    /// Two phones each have an account called Apex. The one already here becomes "Apex #2".
    @Test func aPayoutStaysWithItsAccountWhenItIsRenamed() {
        let ledger = Ledger(file: nil)
        ledger.change { $0.accounts.append(PropAccount(name: "Apex", start: 50_000, maxLoss: 2_000, rule: .fixed)) }
        let mine = ledger.book.accounts[0].id
        ledger.add(Money(kind: .payout, amount: 500, account: "Apex"))
        ledger.renameAccount(mine, to: "Apex #2")
        ledger.change { $0.accounts.append(PropAccount(name: "Apex", start: 25_000, maxLoss: 1_000, rule: .fixed)) }

        ledger.remove(ledger.book.money[0])
        #expect(ledger.account(mine)?.balance == 50_000)
        #expect(ledger.account(named: "Apex")?.balance == 25_000)
    }

    /// The check-in remembers which account it handed over, by name. If that isn't renamed too, opening the
    /// check-in again hands over the morning's room a second time, and the day's losses are gone.
    @Test func lossesStayWhenTheCheckInIsOpenedAfterARename() {
        let ledger = Ledger(file: nil)
        ledger.take(Account(name: "Apex", room: 2_000))
        let mine = ledger.book.accounts[0].id
        var loss = Trade(result: -300)
        loss.account = mine
        ledger.add(loss, promise: nil)
        #expect(ledger.account(mine)?.room(on: TradingDay()) == 1_700)

        ledger.renameAccount(mine, to: "Apex #2")
        ledger.take(Account(name: "Apex #2", room: 2_000))
        #expect(ledger.account(mine)?.room(on: TradingDay()) == 1_700)
    }
}
