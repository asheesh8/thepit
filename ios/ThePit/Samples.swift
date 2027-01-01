#if DEBUG
import Foundation

/// Made-up days for pictures and tests. Nothing here belongs to a real trader.
enum Samples {
    @MainActor static func pit(_ arguments: [String]) -> Pit {
        if let i = arguments.firstIndex(of: "-at"), i + 1 < arguments.count, let date = ISO8601DateFormatter().date(from: arguments[i + 1]) {
            Clock.shift = date.timeIntervalSinceNow
        }
        // Filmed in slow motion, then played at full speed, because a simulator draws too few pictures a second.
        if arguments.contains("-slow") { Motion.pace = 5 }
        let defaults = UserDefaults(suiteName: "uitest")!
        let file = URL.temporaryDirectory.appending(path: "uitest/ledger.json")
        if !arguments.contains("-keep") {
            defaults.removePersistentDomain(forName: "uitest")
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        }
        let store = Store(defaults: defaults), ledger = Ledger(file: file)
        let day = TradingDay()
        if arguments.contains("-yesterday") { yesterday(store, ledger, day.previous) }
        if arguments.contains("-gym") { store.habit = .gym }
        if arguments.contains("-demo") { demo(store, ledger, day) }
        if arguments.contains("-signed") { store.sign(checkIn(day, at: Clock.now.addingTimeInterval(-3600))) }
        if arguments.contains("-demo"), let account = store.today(day).account { ledger.take(account) }
        let account = Secrets(read: { nil }, save: { _ in true })
        let pit = Pit(store: store, ledger: ledger, sync: Sync(server: arguments.contains("-server") ? pretend : nil, file: file.deletingLastPathComponent().appending(path: "account.json"), secrets: account, store: store, ledger: ledger),
                   floor: Floor(home: arguments.contains("-floor") ? PretendFloor(ledger: ledger, signed: !arguments.contains("-unsigned"), alone: arguments.contains("-nobody"), defaults: defaults) : nil, defaults: defaults), defaults: defaults)
        if arguments.contains("-calls") { pretendCalls(pit, arguments) }
        return pit
    }

    /// Stands in for ThePit's server in pictures. It knows one password and keeps nothing.
    /// The real thing is tested in ios/LocalServer.
    private static var pretend: Server {
        Server(address: URL(string: "https://example.invalid")!, key: "") { request in
            let body = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any] ?? [:]
            var reply: Any = [:] as [String: Any]
            if request.url!.path.hasSuffix("my_notices") {
                func notice(_ kind: String, _ who: String, _ minutes: Double, _ symbol: String? = nil, _ words: String? = nil) -> [String: Any] {
                    var row: [String: Any] = ["id": UUID().uuidString, "kind": kind, "who": who, "at": ISO8601DateFormatter().string(from: Clock.now.addingTimeInterval(-minutes * 60))]
                    row["photo"] = ["marcus": PretendPictures.marcus, "dee_trades": PretendPictures.dee, "kofi": PretendPictures.kofi, "lena_es": PretendPictures.lena][who]; row["symbol"] = symbol; row["words"] = words
                    return row
                }
                reply = [notice("comment", "marcus", 12, "MNQ", "You waited for the sweep. Good."), notice("props", "dee_trades", 40, "MNQ"),
                         notice("callout", "kofi", 180, "MES", "That was a chase."), notice("follow", "lena_es", 1_500)]
            } else if request.url!.path.hasSuffix("token") {
                guard body["password"] as? String == "correct" else { return (Data(), 400) }
                reply = ["access_token": "a", "refresh_token": "b", "expires_in": 3600, "user": ["id": UUID().uuidString, "email": body["email"]!]] as [String: Any]
            } else if let changes = body["changes"] as? [[String: Any]] {
                let items = changes.enumerated().map { i, change in change.merging(["rev": i + 1]) { $1 } }
                reply = ["rev": items.count, "items": items] as [String: Any]
            }
            return (try JSONSerialization.data(withJSONObject: reply), 200)
        }
    }

    private static func checkIn(_ day: TradingDay, at date: Date? = nil, sleep: CheckIn.Sleep = .sixToSeven, push: CheckIn.Push = .nothing,
                                argument: CheckIn.Argument = .no, mood: CheckIn.Mood = .calm, habit: Habit.Answer? = nil) -> CheckIn {
        var c = CheckIn(day: day)
        if let habit { c.habit = .gym; c.habitAnswer = habit }
        c.sleep = sleep; c.mood = mood; c.push = push
        c.answer(argument: argument); c.keptGoing = true
        c.body = .fine
        c.account = Account(name: "Topstep 50K Combine", room: 700)
        c.stop = .init(loss: 300, trades: 3)
        c.setup = .sweep; c.level = .asiaHigh; c.promise = .walkAway
        c.signedAt = date ?? day.middle.addingTimeInterval(-3 * 3600)
        return c
    }

    private static func yesterday(_ store: Store, _ ledger: Ledger, _ day: TradingDay) {
        var c = checkIn(day)
        c.account = Account(name: "Topstep 50K", room: 700)
        c.stop = .init(loss: 300, trades: 2)
        store.sign(c)
        ledger.change { book in
            var account = PropAccount(name: "Topstep 50K", start: 50_000, maxLoss: 2_000, rule: .highestClose, lock: 50_000, balance: 50_200, highest: 51_500, now: day.middle)
            account.type(balance: 50_200, closed: true, now: day.middle)
            book.accounts = [account]
            book.closings = [Closing(day: day, traded: false, note: "Don’t touch the first five minutes.", signedAt: day.middle)]
        }
    }

    /// Twenty-six closed days, three accounts, and some fees.
    private static func demo(_ store: Store, _ ledger: Ledger, _ today: TradingDay) {
        var days: [TradingDay] = []
        var day = today.previous
        for _ in 0..<26 { days.insert(day, at: 0); day = day.previous }
        let short: Set = [1, 4, 7, 11, 15, 18, 24], broke: [Int: Closing.Kept] = [1: .pastLoss, 4: .tooMany, 6: .movedStop, 11: .tooMany, 18: .pastLoss, 24: .tooMany]
        let topstep = Plan.all.first { $0.name == "50K Combine" }!.account(balance: 50_200, highest: 51_500)
        for (i, day) in days.enumerated() {
            store.sign(checkIn(day, sleep: short.contains(i) ? .fiveToSix : .sevenPlus, push: i % 4 == 1 ? .loss : .nothing, habit: i % 3 == 0 ? .later : i % 3 == 1 ? .done : .notToday))
            let rest = i == 2 || i == 10 || i == 23
            ledger.change { book in
                if !rest {
                    for n in 0..<(i == 24 ? 4 : 1 + i % 2) {
                        let off = broke[i] != nil && n > 0 || i == 1
                        book.trades.append(Trade(at: day.middle.addingTimeInterval(Double(n) * 360 - 7200), day: day, result: off ? -[80, 120, 95, 140][n % 4] : i % 3 == 0 ? 220 : -75,
                                                 side: n % 2 == 0 ? .short : .long, market: i % 5 == 0 ? "MES" : "MNQ", account: topstep.id, inPlan: !off, tag: off ? (i == 4 ? .bored : .chased) : nil, handled: off ? nil : .leftAlone))
                    }
                }
                book.closings.append(Closing(day: day, traded: !rest, kept: rest ? nil : broke[i] ?? .kept, hit: rest ? nil : .little,
                                             note: i == 25 ? "wait for the sweep, don’t guess it" : "", signedAt: day.middle))
            }
        }
        ledger.change { book in
            book.accounts = [topstep,
                             PropAccount(name: "Apex 50K intraday", start: 50_000, maxLoss: 2_000, rule: .highestBalance, target: 3_000, rulesChecked: Plan.checked, balance: 51_000, highest: 51_350),
                             PropAccount(name: "Lucid 25K", start: 25_000, maxLoss: 0, rule: .unknown)]
            book.money = [Money(kind: .fee, amount: 165, account: "Apex 50K intraday", day: today),
                          Money(kind: .fee, amount: 95, account: "Topstep 50K Combine", day: today)]
        }
    }
}
#endif
