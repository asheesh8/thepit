import Foundation
import Testing

@testable import ThePit

/// Check-ins moved from `UserDefaults` to a file. Nobody may lose one on the way.
@MainActor struct CheckInFileTests {
    private let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/check-ins.json")
    private let defaults = UserDefaults(suiteName: UUID().uuidString)!
    private let december30 = TradingDay(ISO8601DateFormatter().date(from: "2026-12-30T14:00:00Z")!)
    private let december31 = TradingDay(ISO8601DateFormatter().date(from: "2026-12-31T14:00:00Z")!)
    private let january1 = TradingDay(ISO8601DateFormatter().date(from: "2027-01-01T14:00:00Z")!)

    private func open() -> CheckInStore { CheckInStore(file: file, defaults: defaults) }
    private func putOldCheckIns() { defaults.set(Data(Self.savedByTheFirstVersion.utf8), forKey: "check-in") }

    @Test func checkInsFromTheFirstVersionMove() {
        putOldCheckIns()
        for store in [open(), open()] {
            #expect(store.signed.map(\.day) == [december30, december31])
            #expect(store.signed.last?.stop == .init(loss: 200, trades: 1))
            #expect(store.today(january1).sleep == .under5)
            #expect(store.accounts.map(\.name) == ["Apex", "Topstep 50K"])
            #expect(store.habit == .gym)
        }
        #expect(
            defaults.data(forKey: "check-in") == Data(Self.savedByTheFirstVersion.utf8),
            "an older version finds it"
        )
    }

    /// The old value stays where it is, so it must not undo what was changed since.
    @Test func whatWasBroughtOverIsNotBroughtTwice() {
        putOldCheckIns()
        open().habit = nil
        open().replace(accounts: [])
        #expect(open().habit == nil)
        #expect(open().accounts.isEmpty)
    }

    /// Someone goes back to the first version, signs a day there, and updates again.
    @Test func aDaySignedInAnOlderVersionComesAlong() throws {
        open().habit = .walk
        putOldCheckIns()
        #expect(open().signed.count == 2)
        let later = Self.savedByTheFirstVersion.replacingOccurrences(of: #""day":30}"#, with: #""day":29}"#)
        #expect(later != Self.savedByTheFirstVersion)
        defaults.set(Data(later.utf8), forKey: "check-in")
        #expect(open().signed.count == 3)
    }

    @Test func anUpdateKeepsTheCheckInsAsItFoundThem() throws {
        CheckInStore(file: file, defaults: defaults, build: "4").habit = .gym
        let before = try Data(contentsOf: file)
        CheckInStore(file: file, defaults: defaults, build: "5").habit = .run
        _ = CheckInStore(file: file, defaults: defaults, build: "5")

        let copy = file.deletingLastPathComponent().appending(path: "check-ins.before-5.json")
        #expect(try Data(contentsOf: copy) == before)
        open().erase()
        #expect(!FileManager.default.fileExists(atPath: copy.path))
    }

    /// iOS 17 can show nothing at one launch and everything at the next.
    @Test func oldCheckInsThatShowUpLaterAreAdded() {
        var mine = CheckIn(day: december31, sleep: .sevenPlus)
        mine.signedAt = .now
        let early = open()
        early.sign(mine)
        early.keep(CheckIn(day: january1, sleep: .fiveToSix))
        early.habit = .walk

        putOldCheckIns()
        let store = open()
        #expect(store.signed.map(\.day) == [december30, december31])
        #expect(store.signed.last == mine, "the file's own day wins")
        #expect(store.today(january1).sleep == .fiveToSix)
        #expect(store.habit == .walk)
    }

    @Test func anOldDraftDoesNotReopenASignedDay() {
        var mine = CheckIn(day: january1, sleep: .sevenPlus)
        mine.signedAt = .now
        open().sign(mine)
        putOldCheckIns()
        #expect(open().today(january1) == mine)
    }

    @Test func oldCheckInsStayWhereTheyAreUntilTheFileIsSaved() throws {
        open().habit = .run
        putOldCheckIns()
        let lock = try LockedFile(file)
        let store = open()
        #expect(store.isLocked)
        store.habit = .walk
        #expect(store.saveFailed)
        #expect(defaults.data(forKey: "check-in") != nil)

        try lock.unlock()
        #expect(open().habit == .run)
        #expect(open().signed.count == 2)
    }

    @Test func anOldValueThisVersionCannotReadIsLeftAlone() {
        let odd = Data("not a check-in".utf8)
        defaults.set(odd, forKey: "check-in")
        open().habit = .walk
        #expect(defaults.data(forKey: "check-in") == odd)
        #expect(open().habit == .walk)
    }

    @Test func deletingEverythingTakesTheOldValueToo() {
        putOldCheckIns()
        open().erase()
        #expect(open().signed.isEmpty)
        #expect(defaults.data(forKey: "check-in") == nil)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    /// Written by the code of commit 7acf063, with made-up answers.
    private static let savedByTheFirstVersion = """
        {"accounts":[{"room":900,"name":"Apex"},{"room":1200,"name":"Topstep 50K"}],"habit":"gym",
        "draft":{"entryMinutes":5,"sleep":"under5","habit":"gym","keptGoing":false,"day":{"year":2027,"month":1,
        "weekday":6,"day":1}},
        "signed":[{"argument":"no","signedAt":820332300,"stop":{"trades":2,"loss":300},"day":{"year":2026,"month":12,
        "weekday":4,"day":30},"setup":"sweep","level":"asiaHigh","entryMinutes":5,"keptGoing":false,
        "promise":"walkAway","habitAnswer":"later","push":"nothing","account":{"room":1200,"name":"Topstep 50K"},
        "body":"fine","sleep":"sixToSeven","habit":"gym","mood":"calm"},
        {"argument":"no","signedAt":820418700,"stop":{"trades":1,"loss":200},"day":{"day":31,"year":2026,"weekday":5,
        "month":12},"setup":"sweep","level":"asiaHigh","entryMinutes":5,"keptGoing":false,"promise":"walkAway",
        "habitAnswer":"later","push":"nothing","account":{"room":900,"name":"Apex"},"body":"fine",
        "sleep":"sixToSeven","habit":"gym","mood":"calm"}]}
        """
}
