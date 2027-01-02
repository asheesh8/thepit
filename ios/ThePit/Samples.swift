#if DEBUG
import Foundation

/// Made-up days for pictures and tests. Nothing here belongs to a real trader.
enum Samples {
    @MainActor static func pit(_ arguments: [String]) -> Pit {
        if let i = arguments.firstIndex(of: "-at"), i + 1 < arguments.count,
            let date = ISO8601DateFormatter().date(from: arguments[i + 1])
        {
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
        let store = CheckInStore(
            file: file.deletingLastPathComponent().appending(path: "check-ins.json"),
            defaults: defaults
        )
        let ledger = Ledger(file: file)
        let playbook = Playbook(file: file.deletingLastPathComponent().appending(path: "playbook.json"))
        let day = TradingDay()
        if arguments.contains("-yesterday") { yesterday(store, ledger, day.previous) }
        if arguments.contains("-why") { store.why = "to be home when my daughter gets out of school" }
        if arguments.contains("-gym") { store.habit = .gym }
        if arguments.contains("-demo") { demo(store, ledger, day) }
        // Every question answered, and not signed yet. After the older days, because signing one clears what is
        // unfinished.
        if arguments.contains("-ready") {
            var draft = checkIn(day)
            draft.signedAt = nil
            store.keep(draft)
        }
        if arguments.contains("-strategies") { strategies(playbook, store, ledger, day) }
        if arguments.contains("-signed") { store.sign(checkIn(day, at: Clock.now.addingTimeInterval(-3600))) }
        if arguments.contains("-demo"), let account = store.today(day).account { ledger.useRoomFromCheckIn(account) }
        let folder = file.deletingLastPathComponent()
        let home = folder.appending(path: "account.json")
        var session: Server.Session?
        if arguments.contains("-in") {
            let user = UUID()
            session = Server.Session(
                user: user,
                email: "trader@example.com",
                access: "a",
                refresh: "b",
                until: .distantFuture
            )
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? JSONEncoder().encode(Sync.Known(user: user, email: "trader@example.com")).write(to: home)
        }
        let account = Secrets(
            read: { session },
            save: {
                session = $0
                return true
            }
        )
        let sync = Sync(
            server: arguments.contains("-server") ? pretend : nil,
            file: home,
            secrets: account,
            store: store,
            ledger: ledger
        )
        var floorService: PretendFloor?
        if arguments.contains("-floor") {
            floorService = PretendFloor(
                ledger: ledger,
                signed: !arguments.contains("-unsigned"),
                alone: arguments.contains("-nobody"),
                defaults: defaults
            )
        }
        let pit = Pit(
            store: store,
            ledger: ledger,
            sync: sync,
            playbook: playbook,
            floor: Floor(service: floorService, defaults: defaults),
            boss: PitBoss(file: folder.appending(path: "pit-boss.json"), sync: sync, ledger: ledger),
            alertsFile: folder.appending(path: "alerts.json"),
            defaults: defaults
        )
        if arguments.contains("-calls") { pretendCalls(pit, arguments) }
        return pit
    }

    /// One row of what others did about me, as the server sends it.
    private static func notice(
        _ kind: String,
        _ who: String,
        minutesAgo: Double,
        symbol: String? = nil,
        words: String? = nil
    ) -> [String: Any] {
        let photos = [
            "marcus": PretendPictures.marcus,
            "dee_trades": PretendPictures.dee,
            "kofi": PretendPictures.kofi,
            "lena_es": PretendPictures.lena,
        ]
        let date = Clock.now.addingTimeInterval(-minutesAgo * 60)
        var row: [String: Any] = ["id": UUID().uuidString, "kind": kind, "who": who, "at": date.ISO8601Format()]
        row["photo"] = photos[who]
        row["symbol"] = symbol
        row["words"] = words
        return row
    }

    /// Stands in for ThePit's server in pictures. It knows one password and one taken name, and keeps nothing.
    /// The real thing is tested in ios/LocalServer.
    private static var pretend: Server {
        Server(address: URL(string: "https://example.invalid")!, key: "") { request in
            let body = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any] ?? [:]
            let query = request.url!.query() ?? ""
            let new =
                [
                    "access_token": "a", "refresh_token": "b", "expires_in": 3600,
                    "user": ["id": UUID().uuidString, "email": body["email"] ?? "trader@example.com"],
                ] as [String: Any]
            var reply: Any = [:] as [String: Any]
            switch request.url!.lastPathComponent {
            case "token":
                guard query.contains("refresh_token") || body["password"] as? String == "correct" else {
                    return (Data(), 400)
                }
                reply = new
            case "sign-in":
                guard body["password"] as? String == "correct" else {
                    return (
                        Data(#"{"error":"Wrong username or password. You can also sign in with your email."}"#.utf8),
                        400
                    )
                }
                reply = new
            case "signup": reply = new
            case "my_notices":
                reply = [
                    notice(
                        "comment",
                        "marcus",
                        minutesAgo: 12,
                        symbol: "MNQ",
                        words: "You waited for the sweep. Good."
                    ),
                    notice("props", "dee_trades", minutesAgo: 40, symbol: "MNQ"),
                    notice("callout", "kofi", minutesAgo: 180, symbol: "MES", words: "That was a chase."),
                    notice("follow", "lena_es", minutesAgo: 1_500),
                ]
            case "pit-boss":
                // Long enough to see that it is reading.
                try await Task.sleep(for: .seconds(2))
                guard let answer = pitBossAnswer else { return (Data(), 429) }
                reply = answer
            case "profiles": reply = query.contains("eq.taken") ? [["id": UUID().uuidString]] : []
            case "entries" where request.httpMethod != "GET" || query.contains("trade_context=eq.backtest"):
                reply = [[String: Any]]()
            case "entries":
                func trade(_ n: Int, _ symbol: String, _ side: String, _ pnl: Double?, _ text: String, hoursAgo: Double)
                    -> [String: Any]
                {
                    [
                        "id": "00000000-0000-0000-0000-00000000000\(n)", "symbol": symbol, "direction": side,
                        "pnl": pnl.map { $0 as Any } ?? NSNull(), "reflection": text,
                        "created_at": Clock.now.addingTimeInterval(-hoursAgo * 3600).ISO8601Format(),
                    ]
                }
                reply = [
                    trade(
                        1,
                        "NQ",
                        "long",
                        -400,
                        "Practice account. Entered before London high was swept.",
                        hoursAgo: 1
                    ), trade(2, "ES", "short", nil, "", hoursAgo: 25),
                ]
            case "pinned_rules":
                reply = [
                    ["id": UUID().uuidString, "body": "No trades in the first five minutes."],
                    ["id": UUID().uuidString, "body": "Two losses and I’m done."],
                ]
            case "prop_accounts", "backtest_reflections": reply = []
            // One other trader has shared one strategy.
            case "strategies":
                reply =
                    query.contains("is_public=is.true")
                    ? [
                        [
                            "id": "6b1f0c1e-3c53-4c53-9a53-0f4c1f9d7a11", "user_id": UUID().uuidString,
                            "name": "Silver bullet", "is_public": true, "profiles": ["username": "nightdesk"],
                            "setup_conditions": "a fair value gap between 10 and 11",
                            "entry_rules": "price comes back to the gap", "stop_rules": "behind the gap",
                            "take_profit_rules": "twice my risk",
                        ]
                    ] : [[String: Any]]()
            default:
                if let changes = body["changes"] as? [[String: Any]] {
                    let items = changes.enumerated().map { i, change in change.merging(["rev": i + 1]) { $1 } }
                    reply = ["rev": items.count, "items": items] as [String: Any]
                }
            }
            return (try JSONSerialization.data(withJSONObject: reply), 200)
        }
    }

    /// Nil once Pit Boss is done for the day.
    private static var pitBossAnswer: [String: Any]? {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-boss-done") { return nil }
        return arguments.contains("-boss-help") ? kindWords : critique
    }

    /// Written by hand for pictures. No AI was asked.
    private static let critique: [String: Any] = [
        "text": "You had a plan. You chased anyway.",
        "parts": [
            "verdict": "You had a plan. You chased anyway.",
            "happened": "You said you’d wait for a sweep of Asia high, then a 5-minute entry. This trade had neither. "
                + "You wrote “chased it” yourself, so you knew before the $100 was gone.",
            "right": "You logged it straight away, and you wanted your next setup, not your money back.",
            "next": "Before you click, say the setup out loud. If you can’t name it, it isn’t in your plan.",
        ],
    ]

    /// What comes back when a trader writes that they are in trouble. Also written by hand.
    private static let kindWords: [String: Any] = [
        "text": "This matters more than any trade. You don’t have to carry it alone.\n\n"
            + "Please talk to someone you trust today, or to one of the people below."
    ]

    private static func checkIn(
        _ day: TradingDay,
        at date: Date? = nil,
        sleep: CheckIn.Sleep = .sixToSeven,
        push: CheckIn.Push = .nothing,
        argument: CheckIn.Argument = .no,
        mood: CheckIn.Mood = .calm,
        habit: Habit.Answer? = nil
    ) -> CheckIn {
        var c = CheckIn(day: day)
        if let habit {
            c.habit = .gym
            c.habitAnswer = habit
        }
        c.sleep = sleep
        c.mood = mood
        c.push = push
        c.answer(argument: argument)
        c.keptGoing = true
        c.body = .fine
        c.account = Account(name: "Topstep 50K Combine", room: 700)
        c.stop = .init(loss: 300, trades: 3)
        c.setup = .sweep
        c.level = .asiaHigh
        c.promise = .walkAway
        c.signedAt = date ?? day.middle.addingTimeInterval(-3 * 3600)
        return c
    }

    /// Two strategies, a run of tests, a write-up, and a few real trades of the first one.
    @MainActor private static func strategies(
        _ playbook: Playbook,
        _ store: CheckInStore,
        _ ledger: Ledger,
        _ today: TradingDay
    ) {
        var sweep = Strategy(name: "London sweep", at: today.previous.middle)
        sweep.words = [
            .setup: "a sweep of London low", .entry: "the 5-minute closes back inside", .stop: "past the sweep",
            .target: "the other side of the range",
            .risk: "$100, two tries a day", .mistakes: "getting in before the sweep", .mantra: "no sweep, no trade",
        ]
        // The way people write on the website.
        var gap = Strategy(name: "4-hour gap fade", at: today.previous.previous.middle)
        gap.words = [
            .market: "NQ, ES", .setup: "Price trades into an open 4-hour gap.\nAsia range is small.",
            .entry: "First 5-minute close back out of the gap",
        ]
        let results: [Double] = [1, -1, 2, -1, -1, 3, 2, -1, 0, 1, -1, 2, -1, 2]
        let tests = results.enumerated().map { i, r in
            TestTrade(
                strategy: sweep.id,
                at: today.previous.middle.addingTimeInterval(Double(i) * 60),
                side: i % 3 == 0 ? .short : .long,
                market: "MNQ",
                result: r * 100,
                risk: 100,
                note: i == 5 ? "waited for the second sweep" : ""
            )
        }
        playbook.keep { book in
            book.strategies = [sweep, gap]
            book.tests = tests
            book.desks = [sweep.id: .init(market: "MNQ", risk: 100)]
            book.writeUps = [
                WriteUp(
                    strategy: sweep.id,
                    title: "\(tests.count) tests, \(today.previous.short)",
                    body: "it works best in the first hour",
                    tests: tests.count,
                    lesson: "wait for the close",
                    next: "test 20 more before I trade it",
                    at: today.previous.middle.addingTimeInterval(3600)
                )
            ]
        }
        ledger.change { book in
            for i in book.trades.indices where book.trades[i].inPlan && i % 5 == 0 {
                book.trades[i].strategy = sweep.id
            }
        }
    }

    @MainActor private static func yesterday(_ store: CheckInStore, _ ledger: Ledger, _ day: TradingDay) {
        var c = checkIn(day)
        c.account = Account(name: "Topstep 50K", room: 700)
        c.stop = .init(loss: 300, trades: 2)
        store.sign(c)
        ledger.change { book in
            var account = PropAccount(
                name: "Topstep 50K",
                start: 50_000,
                maxLoss: 2_000,
                rule: .highestClose,
                lock: 50_000,
                balance: 50_200,
                highest: 51_500,
                now: day.middle
            )
            account.type(balance: 50_200, closed: true, now: day.middle)
            book.accounts = [account]
            book.closings = [
                Closing(day: day, traded: false, note: "Don’t touch the first five minutes.", signedAt: day.middle)
            ]
        }
    }

    /// Twenty-six closed days, three accounts, and some fees.
    @MainActor private static func demo(_ store: CheckInStore, _ ledger: Ledger, _ today: TradingDay) {
        var days: [TradingDay] = []
        var day = today.previous
        for _ in 0..<26 {
            days.insert(day, at: 0)
            day = day.previous
        }
        let short: Set = [1, 4, 7, 11, 15, 18, 24]
        let broke: [Int: Closing.Kept] = [
            1: .pastLoss, 4: .tooMany, 6: .movedStop, 11: .tooMany, 18: .pastLoss, 24: .tooMany,
        ]
        let topstep = Plan.all.first { $0.name == "50K Combine" }!.account(balance: 50_200, highest: 51_500)
        for (i, day) in days.enumerated() {
            store.sign(
                checkIn(
                    day,
                    sleep: short.contains(i) ? .fiveToSix : .sevenPlus,
                    push: i % 4 == 1 ? .loss : .nothing,
                    habit: i % 3 == 0 ? .later : i % 3 == 1 ? .done : .notToday
                )
            )
            let rest = i == 2 || i == 10 || i == 23
            ledger.change { book in
                if !rest {
                    for n in 0..<(i == 24 ? 4 : 1 + i % 2) {
                        let off = broke[i] != nil && n > 0 || i == 1
                        book.trades.append(
                            Trade(
                                at: day.middle.addingTimeInterval(Double(n) * 360 - 7200),
                                day: day,
                                result: off ? -[80, 120, 95, 140][n % 4] : i % 3 == 0 ? 220 : -75,
                                side: n % 2 == 0 ? .short : .long,
                                market: i % 5 == 0 ? "MES" : "MNQ",
                                account: topstep.id,
                                inPlan: !off,
                                tag: off ? (i == 4 ? .bored : .chased) : nil,
                                handled: off ? nil : .leftAlone
                            )
                        )
                    }
                }
                book.closings.append(
                    Closing(
                        day: day,
                        traded: !rest,
                        kept: rest ? nil : broke[i] ?? .kept,
                        hit: rest ? nil : .little,
                        note: i == 25 ? "wait for the sweep, don’t guess it" : "",
                        signedAt: day.middle
                    )
                )
            }
        }
        ledger.change { book in
            book.accounts = [
                topstep,
                PropAccount(
                    name: "Apex 50K intraday",
                    start: 50_000,
                    maxLoss: 2_000,
                    rule: .highestBalance,
                    target: 3_000,
                    rulesChecked: Plan.checked,
                    balance: 51_000,
                    highest: 51_350
                ),
                PropAccount(name: "Lucid 25K", start: 25_000, maxLoss: 0, rule: .unknown),
            ]
            book.money = [
                Money(kind: .fee, amount: 165, account: "Apex 50K intraday", day: today),
                Money(kind: .fee, amount: 95, account: "Topstep 50K Combine", day: today),
            ]
        }
    }
}
#endif
