import XCTest

@testable import ThePit

/// Opens a journal that an older version saved on a real day: an account known only by the dollars typed in the
/// check-in, three trades, and the day closed.
@MainActor final class OldJournalTests: XCTestCase {
    private var folder = URL.temporaryDirectory
    private var file: URL { folder.appending(path: "ledger.json") }
    /// January 1, 2027, 3:10 PM in New York, an hour after the day was closed.
    private let sameAfternoon = Date(timeIntervalSince1970: 1_798_834_200)

    override func setUp() async throws {
        folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(Self.savedBy7acf063.utf8).write(to: file)
        Clock.shift = sameAfternoon.timeIntervalSinceNow
    }

    override func tearDown() async throws {
        Clock.shift = 0
        try? FileManager.default.removeItem(at: folder)
    }

    /// What the app does with the journal when it starts.
    private func openTheJournal() -> Ledger {
        let ledger = Ledger(file: file)
        ledger.open()
        return ledger
    }

    func testOpeningItChangesNothing() async throws {
        let before = try Data(contentsOf: file)
        let ledger = openTheJournal()
        XCTAssertEqual(ledger.book.accounts.map(\.name), ["Apex 50K"])
        XCTAssertEqual(ledger.book.accounts.first?.room(on: TradingDay()), 1_230)
        // Coming back to the app, and leaving the signed check-in again.
        ledger.open()
        ledger.useRoomFromCheckIn(Account(name: "Apex 50K", room: 1_250))
        XCTAssertEqual(try Data(contentsOf: file), before)
    }

    func testTheAccountIsStillThereNextSessionAndAfterARestart() async {
        _ = openTheJournal()
        Clock.shift += 4 * 3600
        _ = openTheJournal()
        let saved = openTheJournal().book
        XCTAssertEqual(saved.accounts.map(\.name), ["Apex 50K"])
        XCTAssertEqual(saved.trades.count, 3)
        XCTAssertEqual(Set(saved.trades.map(\.account)), [saved.accounts.first?.id])
        XCTAssertEqual(saved.closings.count, 1)
    }

    /// Written by the code of 7acf063 with made-up numbers.
    private static let savedBy7acf063 = """
        {
            "taken": {"day":{"year":2027,"weekday":6,"day":1,"month":1},"account":{"name":"Apex 50K","room":1250}},
            "weeks": [], "money": [],
            "accounts": [
                {"id":"E40629B3-F5F3-40FA-915E-41D66C20F7B7", "start":0, "maxLoss":0,
                "day":{"day":1,"weekday":6,"year":2027,"month":1}, "name":"Apex 50K", "rule":"unknown", "mark":0,
                "typedAt":820510800.1252353, "told":1230, "balance":-20}
            ],
            "trades": [
                {"id":"0ECF39DB-E6D5-4A5A-8806-8DD7CF75EBC2", "day":{"year":2027,"weekday":6,"day":1,"month":1},
                "market":"MNQ", "account":"E40629B3-F5F3-40FA-915E-41D66C20F7B7", "inPlan":true,
                "at":820510928.1234658, "side":"long", "note":"", "handled":"leftAlone", "result":50},
                {"id":"CA875AA1-8387-4CB6-8879-3A4284FB8D30", "day":{"year":2027,"weekday":6,"day":1,"month":1},
                "market":"MNQ", "account":"E40629B3-F5F3-40FA-915E-41D66C20F7B7", "inPlan":true, "want":"nextSetup",
                "at":820521633.1234616, "side":"long", "note":"", "handled":"leftAlone", "result":-50},
                {"id":"717C5BC7-3641-46AF-BF5B-4926CDE4F407", "day":{"year":2027,"weekday":6,"day":1,"month":1},
                "market":"MNQ", "account":"E40629B3-F5F3-40FA-915E-41D66C20F7B7", "inPlan":true, "want":"nextSetup",
                "at":820523265.1234611, "side":"long", "note":"", "handled":"leftAlone", "result":-20}
            ],
            "closings": [
                {"traded":true, "day":{"year":2027,"weekday":6,"day":1,"month":1}, "signedAt":820523287.1234809,
                "hit":"no", "stop":{"trades":3,"loss":200}, "count":3, "note":"", "kept":"kept"}
            ]
        }
        """
}
