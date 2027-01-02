import SwiftUI

/// One trade: the result, whether it was in the plan, and my note. Everything else is behind one row.
struct TradeView: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @Environment(\.pitWidth) private var width
    /// The note while I am changing it.
    @State private var draft: String?
    @State private var isRemoving = false

    var body: some View {
        if let trade = pit.ledger.book.trades.first(where: { $0.id == id }) {
            page(trade)
                .confirmationDialog("Remove this trade?", isPresented: $isRemoving, titleVisibility: .visible) {
                    Button("Remove it", role: .destructive) {
                        pit.ledger.remove(trade)
                        pit.page = pit.waysBack.fromTrade
                    }
                } message: {
                    Text("The account’s balance goes back too, unless you typed it after this trade.")
                }
        } else {
            Color.paper.onAppear { pit.page = pit.waysBack.fromTrade }
        }
    }

    private func page(_ trade: Trade) -> some View {
        Screen {
            BackBar(to: pit.name(of: pit.waysBack.fromTrade)) {
                pit.page = pit.waysBack.fromTrade
            } trailing: {
                MoreMenu { Button("Remove this trade", role: .destructive) { isRemoving = true } }
            }
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    whatHappened(trade)
                    Block {
                        BlockRow(
                            name: trade.note.isEmpty ? "Note, chart and more" : "Account, chart and more",
                            symbol: .chart
                        ) {
                            pit.page = .moreOfTrade(id)
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
            if draft != nil {
                NotePanel(trade: id, draft: $draft)
            } else {
                BossButton(subject: .trade(id))
                shareButton
            }
        }
    }

    @ViewBuilder private var shareButton: some View {
        if pit.floor.service != nil {
            PanelButton(label: "Share it", symbol: .share, filled: false) {
                pit.show(.floor)
                pit.floor.path = [.init(.share(id))]
            }
            .padding(.bottom, 6)
        }
    }

    /// "Micro Nasdaq, 10:07 AM"
    private func marketAndTime(_ trade: Trade) -> String {
        let time = trade.time(today: pit.day)
        return MarketFamily.fullName(of: trade.market).map { "\($0), \(time)" } ?? time
    }

    private func whatHappened(_ trade: Trade) -> some View {
        Block {
            HStack(spacing: 12) {
                MarketTile(market: trade.market)
                VStack(alignment: .leading, spacing: 1) {
                    Text(trade.name).font(.pitButton(18))
                    Text(marketAndTime(trade)).font(.pitLabel(15)).foregroundStyle(Color.soft)
                }
            }
            .padding(.horizontal, 14).padding(.top, 14)
            BigNumber(text: trade.result.signedDollars, size: 104, width: max(width - 20, 100))
                .padding(.horizontal, 14).padding(.top, 24)
            Text(trade.planLine)
                .font(.pitButton(22)).tracking(-0.4)
                .foregroundStyle(trade.inPlan ? Color.ink : .mark)
                .padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 20)
            if !trade.note.isEmpty {
                Hair()
                Button {
                    draft = trade.note
                } label: {
                    Text(trade.note)
                        .font(.custom(PitFont.regular, size: 18, relativeTo: .body))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(Pressed())
                .accessibilityHint("Changes the note")
            }
        }
    }
}

extension Trade {
    /// "Short MNQ"
    var name: String { "\(side.rawValue.capitalized) \(market)" }

    /// "10:07 AM", with the day's name when it wasn't today.
    func time(today: TradingDay) -> String {
        let time = at.formatted(date: .omitted, time: .shortened)
        return day == today ? time : "\(day.name), \(time)"
    }

    /// "Not in my plan. I chased it."
    var planLine: String {
        let plan = inPlan ? "In my plan." : "Not in my plan."
        if let tag { return "\(plan) I \(tag.label)." }
        // Leaving a planned trade alone is what should happen, so it goes without saying.
        guard let handled, handled != .leftAlone else { return plan }
        return "\(plan) I \(handled.label)."
    }
}

/// Where a note on a trade is written.
struct NotePanel: View {
    let trade: UUID
    /// Nothing once the note is kept.
    @Binding var draft: String?
    @Environment(Pit.self) private var pit

    var body: some View {
        let text = Binding {
            draft ?? ""
        } set: {
            draft = $0
        }
        Line(label: "What do you want to remember?", text: text, limit: 200, done: keep)
        PanelButton(label: "Keep the note", action: keep).padding(.vertical, 12)
    }

    private func keep() {
        guard let draft else { return }
        pit.ledger.write(note: draft, on: trade)
        self.draft = nil
    }
}
