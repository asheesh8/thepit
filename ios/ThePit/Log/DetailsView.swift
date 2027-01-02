import SwiftUI

/// Prices and risk for one trade. Everything here can stay empty.
struct DetailsView: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @State private var entry = ""
    @State private var exit = ""
    @State private var risk = ""
    @FocusState private var typing: Field?
    private enum Field { case entry, exit, risk }

    var body: some View {
        if let trade = pit.ledger.book.trades.first(where: { $0.id == id }) {
            Screen {
                BackBar(to: "More") {
                    pit.page = .moreOfTrade(id)
                } trailing: {
                }
                PageTitle(text: "Entry, exit and risk")
            } content: {
                ScrollView {
                    Block {
                        field("Got in at", $entry, .entry)
                        Hair()
                        field("Got out at", $exit, .exit)
                        Hair()
                        field("Risked", $risk, .risk)
                    }
                    .padding(.vertical, 12)
                }
                .scrollDismissesKeyboard(.interactively)
                .background(Color.ground)
            } panel: {
                PanelButton(label: "Keep it", action: keep).padding(.bottom, 6)
            }
            .onAppear { fill(from: trade.details) }
        } else {
            Color.paper.onAppear { pit.page = .tabs }
        }
    }

    private func field(_ label: String, _ text: Binding<String>, _ field: Field) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).font(.custom(PitFont.regular, size: 19, relativeTo: .body))
            if field == .risk { Text("dollars").font(.pitLabel(15)).foregroundStyle(Color.soft) }
            TextField("", text: text, prompt: Text("Add").foregroundStyle(Color.soft))
                .font(.pitBold(24))
                .multilineTextAlignment(.trailing)
                .keyboardType(field == .risk ? .numberPad : .decimalPad)
                .tint(Color.mark)
                .focused($typing, equals: field)
                .onChange(of: text.wrappedValue) { _, typed in
                    let allowed = typed.filter { $0.isNumber || (field != .risk && ".,".contains($0)) }
                    text.wrappedValue = String(allowed.prefix(10))
                }
                .accessibilityLabel(label)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .onTapGesture { typing = field }
    }

    private func fill(from details: TradeDetails?) {
        entry = details?.entry?.price.replacing(",", with: "") ?? ""
        exit = details?.exit?.price.replacing(",", with: "") ?? ""
        risk = details?.risk.map(String.init) ?? ""
    }

    private func keep() {
        let typedRisk = Int(risk) ?? 0
        let details = TradeDetails(
            entry: Double(typedPrice: entry),
            exit: Double(typedPrice: exit),
            risk: typedRisk > 0 ? typedRisk : nil
        )
        pit.ledger.write(details: details, on: id)
        pit.page = .moreOfTrade(id)
    }
}
