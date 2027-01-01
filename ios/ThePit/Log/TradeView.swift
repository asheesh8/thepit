import PhotosUI
import SwiftUI

/// One trade: what happened, and everything I can add to it afterwards.
struct TradeView: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @Environment(\.pitWidth) private var width
    /// The note while I am writing it.
    @State private var draft: String?
    @State private var isRemoving = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var chartFailed = false

    var body: some View {
        if let trade = pit.ledger.book.trades.first(where: { $0.id == id }) {
            page(trade)
                .task(id: pickedPhoto) { await keepChart(for: trade) }
                .confirmationDialog("Remove this trade?", isPresented: $isRemoving, titleVisibility: .visible) {
                    Button("Remove it", role: .destructive) {
                        pit.ledger.remove(trade)
                        pit.page = .tabs
                    }
                } message: {
                    Text("The account’s balance goes back too, unless you typed it after this trade.")
                }
        } else {
            Color.paper.onAppear { pit.page = .tabs }
        }
    }

    private func page(_ trade: Trade) -> some View {
        Screen {
            BackBar(to: pit.under) { pit.page = .tabs } trailing: {
                MoreMenu { Button("Remove this trade", role: .destructive) { isRemoving = true } }
            }
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    whatHappened(trade)
                    chart(trade)
                    extras(trade)
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
            panel(trade)
        }
    }

    // MARK: What happened

    private func whatHappened(_ trade: Trade) -> some View {
        Block(marked: !trade.inPlan) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(trade.side.rawValue.capitalized) \(trade.market)").font(.pitButton(19))
                Spacer(minLength: 12)
                Text("\(trade.day.name), \(trade.at.formatted(date: .omitted, time: .shortened))")
                    .font(.pitLabel(15)).foregroundStyle(Color.soft)
            }
            .padding(.horizontal, 14).padding(.top, 12)
            BigNumber(text: trade.result.signedDollars, size: 84, width: max(width - 20, 100))
                .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 12)
            Hair()
            FactsRow(facts(trade))
            if let reason = longReason(trade) {
                Hair()
                BlockRow(name: "What happened", value: "I \(reason)", style: .over)
            }
            if !trade.note.isEmpty {
                Hair()
                BlockRow(name: "My note", value: trade.note, style: .over) { draft = trade.note }
            }
        }
    }

    private func facts(_ trade: Trade) -> [Fact] {
        var plan = trade.inPlan ? "Yes" : "No"
        if let tag = trade.tag, longReason(trade) == nil { plan += ", \(tag.label)" }
        var facts = [Fact(name: "In the plan?", value: plan, warns: !trade.inPlan)]
        if let handled = trade.handled { facts.append(Fact(name: "Once in, I", value: handled.label)) }
        if let want = trade.want { facts.append(Fact(name: "Then I wanted", value: want.label)) }
        return facts
    }

    /// A reason too long to stand beside another fact gets a row of its own.
    private func longReason(_ trade: Trade) -> String? {
        guard let reason = trade.tag?.label, reason.count > 12 else { return nil }
        return reason
    }

    // MARK: What I can add

    @ViewBuilder private func chart(_ trade: Trade) -> some View {
        if trade.hasChart == true, let image = pit.ledger.chart(trade.id) {
            Block { Image(uiImage: image).resizable().scaledToFit().accessibilityLabel("The chart for this trade") }
        }
        if chartFailed {
            Block { BlockRow(name: "That picture couldn’t be saved. Try another one.") }
        }
    }

    private func extras(_ trade: Trade) -> some View {
        Block {
            if trade.note.isEmpty {
                BlockRow(name: "Note", value: "Add") { draft = "" }
                Hair()
            }
            if let account = pit.ledger.account(trade.account) {
                BlockRow(name: "Account", value: account.name) { pit.page = .account(account.id) }
                Hair()
            }
            strategyRow(trade)
            PhotosPicker(selection: $pickedPhoto, matching: .images) {
                BlockRow(name: "Chart", value: trade.hasChart == true ? "Change the picture" : "Add a picture", opens: true)
            }
            .buttonStyle(Pressed())
            Hair()
            BlockRow(name: "Entry and exit", value: trade.details?.prices ?? "Add") { pit.page = .details(id) }
            Hair()
            BlockRow(name: "Risked", value: risked(trade)) { pit.page = .details(id) }
        }
    }

    @ViewBuilder private func strategyRow(_ trade: Trade) -> some View {
        if !pit.playbook.book.strategies.isEmpty {
            let strategy = pit.playbook.strategy(trade.strategy)
            BlockRow(name: "Strategy", value: strategy?.name ?? "None of mine") { pit.open(.link(trade.id)) }
                .accessibilityLabel(strategy.map { "Setup: \($0.name)" } ?? "Not one of my strategies")
            Hair()
        }
    }

    private func risked(_ trade: Trade) -> String {
        guard let risk = trade.details?.risk, let multiple = trade.multiple else { return "Add" }
        return "\(risk.dollars), \(multiple.multiple)"
    }

    // MARK: Panel

    @ViewBuilder private func panel(_ trade: Trade) -> some View {
        if let text = draft {
            Line(label: "What do you want to remember?", text: Binding { text } set: { draft = $0 }, limit: 200, done: keepNote)
            PanelButton(label: "Keep the note", action: keepNote).padding(.vertical, 12)
        } else if pit.floor.home != nil {
            PanelButton(label: "Share it", filled: false) {
                pit.show(.floor)
                pit.floor.path = [.init(.share(id))]
            }
            .padding(.bottom, 6)
        }
    }

    private func keepNote() {
        pit.ledger.write(note: draft ?? "", on: id)
        draft = nil
    }

    private func keepChart(for trade: Trade) async {
        guard let pickedPhoto else { return }
        let data = try? await pickedPhoto.loadTransferable(type: Data.self)
        chartFailed = !pit.ledger.keep(chart: data, for: trade.id)
        self.pickedPhoto = nil
    }
}
