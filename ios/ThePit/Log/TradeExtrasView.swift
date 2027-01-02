import PhotosUI
import SwiftUI

/// What one trade also has: its account, strategy, chart, prices and risk. All of it can stay empty.
struct TradeExtrasView: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    /// The note while I am writing it.
    @State private var draft: String?
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var chartFailed = false

    var body: some View {
        if let trade = pit.ledger.book.trades.first(where: { $0.id == id }) {
            page(trade).task(id: pickedPhoto) { await keepChart() }
        } else {
            Color.paper.onAppear { pit.page = .tabs }
        }
    }

    private func page(_ trade: Trade) -> some View {
        Screen {
            BackBar(to: "Trade") {
                pit.page = .trade(id)
            } trailing: {
            }
            PageTitle(text: trade.name, note: "\(trade.result.signedDollars), \(trade.time(today: pit.day))")
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    chart(trade)
                    rows(trade)
                    afterwards(trade)
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
            if draft != nil { NotePanel(trade: id, draft: $draft) }
        }
    }

    @ViewBuilder private func chart(_ trade: Trade) -> some View {
        if trade.hasChart == true, let image = pit.ledger.chart(trade.id) {
            Block { Image(uiImage: image).resizable().scaledToFit().accessibilityLabel("The chart for this trade") }
        }
        if chartFailed {
            Block { BlockRow(name: "That picture couldn’t be saved. Try another one.") }
        }
    }

    private func rows(_ trade: Trade) -> some View {
        Block {
            if trade.note.isEmpty {
                BlockRow(name: "Note", value: "Add") { draft = "" }
                Hair()
            }
            PhotosPicker(selection: $pickedPhoto, matching: .images) {
                BlockRow(name: "Chart", value: trade.hasChart == true ? "Change it" : "Add a picture", opens: true)
            }
            .buttonStyle(Pressed())
            Hair()
            if !pit.ledger.book.accounts.isEmpty {
                BlockRow(name: "Account", value: pit.ledger.account(trade.account)?.name ?? "None") {
                    pit.page = .accountOfTrade(id)
                }
                Hair()
            }
            strategyRow(trade)
            BlockRow(name: "Entry, exit and risk", value: details(of: trade)) { pit.page = .details(id) }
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

    /// "in at 21,450.25, −1R", or whichever half there is.
    private func details(of trade: Trade) -> String {
        let known = [trade.details?.prices, trade.multiple?.multiple].compactMap { $0 }
        return known.isEmpty ? "Add" : known.joined(separator: ", ")
    }

    /// What I answered when I logged it. It can't be changed, so nothing here opens.
    @ViewBuilder private func afterwards(_ trade: Trade) -> some View {
        if trade.handled != nil || trade.want != nil {
            Block {
                if let handled = trade.handled { BlockRow(name: "Once in, I", value: handled.label) }
                if trade.handled != nil, trade.want != nil { Hair() }
                if let want = trade.want { BlockRow(name: "Then I wanted", value: want.label) }
            }
        }
    }

    private func keepChart() async {
        guard let pickedPhoto else { return }
        let data = try? await pickedPhoto.loadTransferable(type: Data.self)
        chartFailed = !pit.ledger.keep(chart: data, for: id)
        self.pickedPhoto = nil
    }
}
