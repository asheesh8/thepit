import Foundation
import Testing

@testable import ThePit

/// The journal when its file can't be opened, as on an iPhone that restarted and wasn't unlocked.
@MainActor struct LedgerFileTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private var file: URL { folder.appending(path: "ledger.json") }

    private func results() -> [Int] { Ledger(file: file).book.trades.map(\.result) }

    @Test func aJournalThatCannotBeReadIsNeverWrittenOver() throws {
        Ledger(file: file).add(Trade(result: -100), promise: nil)
        let lock = try LockedFile(file)
        let ledger = Ledger(file: file)
        #expect(ledger.isLocked)

        ledger.add(Trade(result: 50), promise: nil)
        #expect(ledger.saveFailed, "the trader hears that it wasn't saved")
        try lock.unlock()
        ledger.save()
        #expect(results() == [-100])
    }

    @Test func anEmptyJournalReadsItsFileAgain() throws {
        Ledger(file: file).add(Trade(result: -100), promise: nil)
        let lock = try LockedFile(file)
        let ledger = Ledger(file: file)
        #expect(ledger.book.trades.isEmpty)

        try lock.unlock()
        ledger.open()
        #expect(ledger.book.trades.map(\.result) == [-100])
        ledger.add(Trade(result: 50), promise: nil)
        #expect(results() == [-100, 50])
    }

    @Test func deletingEverythingAlsoTakesTheCharts() throws {
        let ledger = Ledger(file: file)
        ledger.add(Trade(result: -100), promise: nil)
        let charts = folder.appending(path: "ledger-charts")
        try FileManager.default.createDirectory(at: charts, withIntermediateDirectories: true)
        ledger.erase()
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }
}
