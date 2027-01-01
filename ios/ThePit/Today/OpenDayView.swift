import SwiftUI

/// Today while I can still trade: what I can lose, what I signed, and the three ways a trade can end.
struct OpenDayView: View {
    let state: DayState
    @Environment(Pit.self) private var pit

    var body: some View {
        Screen {
            TabTitle(title: pit.day.name, note: pit.day.short) {}
        } content: {
            GeometryReader { area in
                ScrollView {
                    VStack(spacing: 0) {
                        whatIsLeft
                        Hair()
                        blocks.frame(maxHeight: .infinity, alignment: .top).background(Color.ground)
                    }
                    .frame(minHeight: area.size.height, alignment: .top)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
        } panel: {
            justTraded
            resultButtons
        }
    }

    // MARK: What is left

    private var whatIsLeft: some View {
        VStack(alignment: .leading, spacing: 12) {
            Tally(value: state.left, largest: 132)
            Words(meaning, size: 24)
            if let stop = pit.checkIn.stop {
                LimitRuler(stop: stop.loss, left: state.left, lastLoss: lastLoss)
            }
        }
        .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 10)
    }

    private var meaning: [Phrase] {
        let trades = Phrase.mine(state.tradesLeft.of("more trade") + ".")
        let account = state.account?.name ?? "the account"
        switch state.nearest {
        case .stop: return [.app("left to lose today, in"), trades]
        case .account: return [.app("left before \(account) fails, in"), trades]
        case .daily: return [.app("left of \(account)’s daily limit, in"), trades]
        }
    }

    /// Says when, but only if losing is why the number is lower.
    private var lastLoss: String? {
        guard state.nearest == .stop, state.net < 0 else { return nil }
        guard let trade = pit.ledger.trades(on: pit.day).last(where: \.lost) else { return nil }
        return "lost \(trade.at.formatted(date: .omitted, time: .shortened))"
    }

    // MARK: Blocks

    private var blocks: some View {
        VStack(spacing: 10) {
            SignedSlip(checkIn: pit.checkIn, number: pit.store.signed.count, nextLossCounts: pit.ledger.lossesInARow(on: pit.day) > 0) {
                pit.page = .checkIn
            }
            warningBlock
            if let last = pit.ledger.noteForToday(pit.day) {
                let when = last.day == pit.day.previous ? "Last session" : "On \(last.day.short)"
                Block { BlockRow(name: "\(when) I told myself", value: last.note, style: .over) }
            }
        }
        .padding(.vertical, 10)
    }

    /// Why the number may be wrong, when the app can't be sure of it.
    @ViewBuilder private var warningBlock: some View {
        if let account = state.account, account.rule == .unknown {
            Block {
                BlockRow(name: "I can’t warn you before \(account.name) fails", value: "Tell me how its limit moves", style: .over) {
                    pit.page = .rules(account.id)
                }
            }
        } else if let missing = state.missing {
            Block { BlockRow(name: "Why it’s lower than my log", value: missing, style: .over) }
        } else if let account = state.account, account.rule == .highestBalance, !account.isLocked {
            Block { BlockRow(name: account.name, value: "It counts open profit, so it may have less room than I show.", style: .over) }
        }
    }

    // MARK: Panel

    private var justTraded: some View {
        HStack {
            Text("Just traded? How did it go?").lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 12)
            if state.count > 0 {
                Button { pit.page = .close(pit.day) } label: { Text("Close the day").underline().lineLimit(1) }
                    .buttonStyle(Reach(.trailing))
            }
        }
        .font(.pitLabel(16))
        .frame(minHeight: 44)
        .modifier(Arrives())
    }

    /// All three the same size. A loss isn't the day's main event.
    private var resultButtons: some View {
        HStack(spacing: 0) {
            resultButton("Lost", .lost)
            Color.line.frame(width: 1)
            resultButton("Made", .made)
            Color.line.frame(width: 1)
            resultButton("Even", .even)
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(Color.card)
        .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1).allowsHitTesting(false) }
        .modifier(Arrives())
        .padding(.bottom, 4)
    }

    private func resultButton(_ label: String, _ kind: LogView.Kind) -> some View {
        Flying(text: label, behind: .card) { pit.page = .log(kind) } words: { lifts in
            Text(label).font(.pitBold(24)).tracking(-0.6).lineLimit(1).fixedSize()
                .modifier(lifts)
                .frame(maxWidth: .infinity, minHeight: 54)
                .contentShape(Rectangle())
        }
    }
}
