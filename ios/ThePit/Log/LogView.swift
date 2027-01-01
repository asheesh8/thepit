import PhotosUI
import SwiftUI

/// Logging a trade is finishing a sentence. After a loss it takes about ten seconds.
struct LogView: View {
    enum Kind: CaseIterable {
        case lost, made, even
        var label: String {
            switch self {
            case .lost: "lost money"
            case .made: "made money"
            case .even: "broke even"
            }
        }
    }
    private enum Step { case kind, amount, market, plan, tag, handled, want, logged }

    @Environment(Pit.self) private var pit
    @Environment(Motion.self) private var motion: Motion?
    @State private var kind: Kind?
    @State private var path: [Step]
    @State private var digits = ""
    @State private var side: Trade.Side?
    @State private var market: String?
    @State private var inPlan: Bool?
    @State private var tag: Trade.Tag?
    @State private var handled: Trade.Handled?
    @State private var want: Trade.Want?
    @State private var account: UUID?
    @State private var choosing = Choosing.market
    @State private var typed = ""
    private enum Choosing { case market, other, account }

    init(kind: Kind?) {
        _kind = State(initialValue: kind)
        _path = State(initialValue: [kind == nil ? .kind : kind == .even ? .market : .amount])
    }

    private var amount: Int { Int(digits) ?? 0 }

    var body: some View {
        Asking(left: pit.day.name, back: path.count > 1 && step != .logged ? back : nil, cancel: step == .logged ? nil : { pit.page = .tabs }, phrases: sentence, largest: largest) {
            switch path.last! {
            case .kind:
                Tray(question: "How did it go?") {
                    ForEach(Kind.allCases, id: \.self) { option in
                        Answer(label: option.label, size: 46, height: 76) { kind = option; go(option == .even ? .market : .amount) }
                    }
                }
            case .amount:
                Tray {
                    Keypad(digits: $digits)
                    Main(label: amount > 0 ? "I \(kind == .lost ? "lost" : "made") \(amount.dollars)" : "How much?") { go(.market) }
                        .disabled(amount == 0).padding(.vertical, 8)
                }
            case .market: marketTray
            case .plan:
                Tray(question: planQuestion) {
                    Answer(label: "in my plan", size: 46, height: 84) { inPlan = true; tag = nil; go(.handled) }
                    Answer(label: "not in my plan", size: 46, height: 84) { inPlan = false; handled = nil; go(.tag) }
                }
            case .tag:
                Tray(question: "What happened?") {
                    ForEach(Trade.Tag.allCases, id: \.self) { option in
                        Answer(label: option.label, size: 33, height: 55) { tag = option; next() }
                    }
                }
            case .handled:
                Tray(question: "Once you were in, what did you do?") {
                    ForEach(Trade.Handled.allCases, id: \.self) { option in
                        Answer(label: option.label, size: 38, height: 66) { handled = option; next() }
                    }
                }
            case .want:
                Tray(question: "What do you want right now?") {
                    ForEach(Trade.Want.allCases, id: \.self) { option in
                        Answer(label: option.label, size: 46, height: 84) { want = option; save() }
                    }
                }
            case .logged:
                Tray { Text("Logged.").font(.pitBold(46)).tracking(-1.1).modifier(Arrives()).frame(maxWidth: .infinity, minHeight: 168, alignment: .topLeading) }
                    .task {
                        try? await Task.sleep(for: .seconds(0.55 * Motion.pace))
                        if !Task.isCancelled { pit.show(.today) }
                    }
            }
        }
        .onAppear {
            account = pit.checkIn.account.flatMap { pit.ledger.account(named: $0.name)?.id } ?? pit.ledger.book.accounts.first?.id
            side = pit.ledger.book.trades.last?.side ?? .long
        }
        // No need to wait for it.
        .gesture(TapGesture().onEnded { pit.show(.today) }, including: step == .logged ? .all : .subviews)
        .sensoryFeedback(.selection, trigger: path.count)
    }

    // MARK: Words

    private var step: Step { path.last! }

    private var sentence: [Phrase] {
        var words: [Phrase] = [.app("I")]
        switch kind {
        case nil: return [.app("I"), .blank]
        case .even: words.append(.mine("broke even"))
        case .lost, .made:
            words = [.app(kind == .lost ? "I lost" : "I made")]
            words.append(amount > 0 ? .mine(amount.dollars) : .blank)
        }
        if step == .amount { return words }
        if step == .market { return words + [.blank] }
        words.append(.mine("\(side?.rawValue ?? "") \(market ?? "")."))
        words.append(.app("It was"))
        if step == .plan { return words + [.blank] }
        words.append(.mine(inPlan == true ? "in my plan." : "not in my plan."))
        if step == .tag { return words + [.app("I"), .blank] }
        if step == .handled { return words + [.app("Once in, I"), .blank] }
        if let tag { words += [.app("I"), .mine(tag.label + ".")] }
        if let handled { words += [.app("Once in, I"), .mine(handled.label + ".")] }
        if step == .logged { return want.map { words + [.app("Now I want"), .mine($0.label + ".")] } ?? words }
        return words + [.app("Now I want"), .blank]
    }

    private var largest: CGFloat {
        switch step {
        case .kind: 124
        case .amount: 96
        case .market, .plan: 76
        default: 60
        }
    }

    private var planQuestion: String {
        let question = "Was that trade in your plan?"
        guard pit.checkIn.signedAt != nil else { return question }
        return question + (pit.checkIn.waitingFor.map { "\nYou were waiting for \($0)." } ?? "\nYou said no trade today.")
    }

    // MARK: Market

    private var markets: [String] {
        let used = pit.ledger.book.trades.reversed().map(\.market).filter { !$0.isEmpty }
        var seen = Set<String>()
        return Array((used + Trade.markets).filter { seen.insert($0).inserted }.prefix(5))
    }

    @ViewBuilder private var marketTray: some View {
        switch choosing {
        case .market:
            Tray(question: "Which way, and on what?") {
                HStack(spacing: 0) {
                    ForEach(Trade.Side.allCases, id: \.self) { option in
                        Button { side = option } label: {
                            Text(option.rawValue)
                                .font(.pitBold(44)).tracking(-1.1)
                                .overlay(alignment: .bottom) { if side == option { Rectangle().frame(height: 5).offset(y: -1) } }
                                .opacity(side == option ? 1 : 0.8)
                                .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(Pressed())
                        .accessibilityAddTraits(side == option ? .isSelected : [])
                    }
                }
                Rule(faint: true).padding(.top, 6)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)], spacing: 0) {
                    ForEach(markets, id: \.self) { name in Answer(label: name, size: 40, height: 62) { market = name; go(.plan) } }
                    Answer(label: "Other", size: 40, height: 62) { choosing = .other }
                }
                if let name = pit.ledger.account(account)?.name {
                    Rule(faint: true).padding(.top, 6).modifier(Arrives())
                    Button { choosing = .account } label: {
                        HStack { Text("On \(name)").lineLimit(1); Spacer(); Text("Change") }
                            .modifier(Arrives())
                            .font(.pitBold(17)).frame(minHeight: 48).contentShape(Rectangle())
                    }
                    .buttonStyle(Pressed())
                }
            }
        case .other:
            Tray(question: "Which market?") {
                Line(label: "Symbol", text: $typed, limit: 8) { useTyped() }.textInputAutocapitalization(.characters).autocorrectionDisabled()
                Main(label: "Use \(typed.isEmpty ? "it" : typed.uppercased())", action: useTyped)
                    .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty).padding(.vertical, 12)
            }
        case .account:
            Tray(question: "Which account?") {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(pit.ledger.book.accounts) { option in
                            Answer(label: option.name, size: 30, height: 58) { account = option.id; choosing = .market }
                        }
                        Answer(label: "None of them", size: 30, height: 58) { account = nil; choosing = .market }
                    }
                }
                .frame(maxHeight: 300).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func useTyped() {
        let name = typed.trimmingCharacters(in: .whitespaces).uppercased()
        guard !name.isEmpty else { return }
        market = name; choosing = .market; go(.plan)
    }

    // MARK: Moving

    private func go(_ step: Step) { motion?.move(); path.append(step) }

    private func back() {
        if choosing != .market { choosing = .market } else { motion?.move(); path.removeLast() }
    }

    private func next() { if kind == .lost { go(.want) } else { save() } }

    /// Saved at once. Today takes over as soon as the last answer has landed in the sentence.
    private func save() {
        let result = kind == .lost ? -amount : kind == .made ? amount : 0
        var trade = Trade(at: Clock.now, day: pit.day, result: result, side: side ?? .long, market: market ?? "", account: account,
                          inPlan: inPlan ?? true, tag: tag, handled: handled, want: want)
        // Waiting for a strategy and trading the plan is a trade of that strategy.
        if inPlan == true, pit.checkIn.signedAt != nil, let own = pit.checkIn.own, pit.playbook.strategy(own.id) != nil { trade.strategy = own.id }
        pit.ledger.add(trade, promise: pit.checkIn.signedAt == nil ? nil : pit.checkIn.promise)
        go(.logged)
    }
}

/// Every trade is a sentence, newest first.
struct LogListView: View {
    @Environment(Pit.self) private var pit

    /// Trades written on the website sit under the ones logged here on the same day.
    private var days: [(day: TradingDay, trades: [Trade], website: [Website.Entry])] {
        let here = Dictionary(grouping: pit.ledger.book.trades, by: \.day)
        let there = Dictionary(grouping: pit.sync.website.trades(besides: pit.ledger.book.trades), by: \.day)
        return Set(here.keys).union(there.keys).sorted(by: >).map { ($0, (here[$0] ?? []).reversed(), there[$0] ?? []) }
    }

    private func count(_ trades: Int, _ website: Int) -> String {
        [trades > 0 || website == 0 ? trades.of("trade") : nil, website > 0 ? "\(website) from the website" : nil].compactMap { $0 }.joined(separator: ", ")
    }

    var body: some View {
        Screen {
            JournalTitle()
        } content: {
            if days.isEmpty {
                VStack(alignment: .leading, spacing: 22) {
                    Words([.app("I haven’t"), .mine("logged a trade"), .app("yet.")], size: 72)
                    Words([.app("It takes about ten seconds: how much, which way, and whether it was in my plan.")], size: 26)
                    BringWebsiteTrades().padding(.horizontal, -12)
                }
                .padding(.leading, 24).padding(.trailing, 20)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(days, id: \.day) { group in
                            HStack {
                                Text(name(group.day))
                                Spacer()
                                Text(count(group.trades.count, group.website.count))
                            }
                            .font(.pitLabel(16)).foregroundStyle(Color.soft).padding(.top, 14).padding(.bottom, 8).padding(.horizontal, 24)
                            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                            ForEach(group.trades) { trade in row(trade) }
                            ForEach(group.website) { entry in WebsiteRow(entry: entry) { pit.page = .websiteTrade(entry.id) } }
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
        } panel: {
            Shout(label: "Log a trade", size: 44) { pit.page = .log(nil) }
            Rule(faint: true)
        }
    }

    private func name(_ day: TradingDay) -> String { pit.day.week.contains(day) ? day.name : "\(day.name), \(day.short)" }

    /// Trades outside the plan carry the red mark, the same as a broken limit in Review.
    private func row(_ trade: Trade) -> some View {
        Button { pit.page = .trade(trade.id) } label: {
            VStack(spacing: 0) {
                Rule()
                HStack(alignment: .top, spacing: 14) {
                    Text(trade.result.signedDollars)
                        .font(.pitBold(36)).tracking(-1.6).lineLimit(1).minimumScaleFactor(0.5)
                        .frame(width: 124, height: 36, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Words(trade.short, size: 19)
                        if !trade.note.isEmpty { Text(trade.note).font(.pitLabel(15)).multilineTextAlignment(.leading) }
                    }
                    .padding(.top, 8)
                }
                .padding(.top, 9).padding(.bottom, 13)
            }
            .padding(.horizontal, 24)
            .foregroundStyle(Color.ink)
            .modifier(Marked(on: !trade.inPlan))
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trade.sentence.map(\.text).joined(separator: " "))
        .accessibilityAddTraits(.isButton)
    }
}

extension Trade {
    var short: [Phrase] {
        [.app("\(side == .long ? "Long" : "Short") \(market)."), .plan(inPlan, starts: true)]
            + (tag.map { [.app("I \($0.label).")] } ?? [])
            + (handled.map { $0 == .leftAlone ? [] : [.app("I \($0.label).")] } ?? [])
    }

    var sentence: [Phrase] {
        var words: [Phrase] = result == 0 ? [.app("I"), .mine("broke even")] : [.app(lost ? "I lost" : "I made"), .mine(abs(result).dollars)]
        words += [.mine("\(side.rawValue) \(market)."), .app("It was"), .plan(inPlan)]
        if let tag { words += [.app("I"), .mine(tag.label + ".")] }
        if let handled { words += [.app("Once in, I"), .mine(handled.label + ".")] }
        if let want { words += [.app("I wanted"), .mine(want.label + ".")] }
        return words
    }
}

/// One trade, with room for a note.
struct TradeView: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @State private var note: String?
    @State private var removing = false
    @State private var picked: PhotosPickerItem?
    @State private var chartFailed = false

    var body: some View {
        if let trade = pit.ledger.book.trades.first(where: { $0.id == id }) {
            Screen {
                TopBar(left: "\(trade.day.name), \(trade.at.formatted(date: .omitted, time: .shortened))") {
                    Button("Done") { pit.page = .tabs }.buttonStyle(Reach(.trailing))
                }
            } content: {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Words(trade.sentence, size: 50)
                        if !trade.note.isEmpty, note == nil { Rule(); Words([.app(trade.note)], size: 26) }
                        if let name = pit.ledger.account(trade.account)?.name { Text("On \(name)").font(.pitLabel(16)) }
                        StrategyOfTrade(trade: trade)
                        if trade.hasChart == true, let image = pit.ledger.chart(trade.id) {
                            Image(uiImage: image).resizable().scaledToFit().accessibilityLabel("The chart for this trade")
                        }
                        if chartFailed { Text("That picture couldn’t be saved. Try another one.").font(.pitLabel(16)) }
                    }
                    .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
                }
            } panel: {
                if let text = note {
                    Line(label: "What do you want to remember?", text: Binding { text } set: { note = $0 }, limit: 200) { keep(trade) }
                    Main(label: "Keep the note") { keep(trade) }.padding(.vertical, 12)
                } else {
                    BossButton(subject: .trade(id))
                    HStack {
                        Plain(label: trade.note.isEmpty ? "Add a note" : "Change the note") { note = trade.note }
                        Spacer()
                        PhotosPicker(selection: $picked, matching: .images) {
                            Text(trade.hasChart == true ? "New chart" : "Add a chart").font(.pitBold(20)).frame(minHeight: 50)
                        }
                        Spacer()
                        Plain(label: "Remove") { removing = true }
                    }
                    if pit.floor.home != nil {
                        Rule(faint: true)
                        Plain(label: "Share on the Floor") { pit.show(.floor); pit.floor.path = [.init(.share(id))] }
                    }
                }
                Rule(faint: true)
            }
            .task(id: picked) {
                guard let picked else { return }
                let data = try? await picked.loadTransferable(type: Data.self)
                chartFailed = !pit.ledger.keep(chart: data, for: trade.id)
                self.picked = nil
            }
            .confirmationDialog("Remove this trade?", isPresented: $removing, titleVisibility: .visible) {
                Button("Remove it", role: .destructive) { pit.ledger.remove(trade); pit.page = .tabs }
            } message: { Text("The account’s balance goes back too, unless you typed it after this trade.") }
        } else {
            Color.paper.onAppear { pit.page = .tabs }
        }
    }

    private func keep(_ trade: Trade) {
        let text = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        pit.ledger.change { book in
            if let i = book.trades.firstIndex(where: { $0.id == trade.id }) { book.trades[i].note = text }
        }
        note = nil
    }
}
