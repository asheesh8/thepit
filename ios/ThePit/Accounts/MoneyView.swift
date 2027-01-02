import SwiftUI

/// What trading costs me and what it paid this year, month by month.
struct MoneyView: View {
    @Environment(Pit.self) private var pit
    @State private var removing: Money?

    private struct Month: Identifiable {
        let name: String
        let items: [Money]
        var id: String { name }
    }

    private var thisYear: [Money] {
        pit.ledger.book.money.filter { $0.day.year == pit.day.year }.sorted { $0.day > $1.day }
    }

    /// Newest month first.
    private var months: [Month] {
        Dictionary(grouping: thisYear, by: \.day.month)
            .sorted { $0.key > $1.key }
            .map { Month(name: $0.value[0].day.monthName, items: $0.value) }
    }

    var body: some View {
        Screen {
            BackBar(to: "Accounts") {
                pit.show(.accounts)
            } trailing: {
            }
            PageTitle(text: "Fees and payouts")
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    Block {
                        Words(sentence, size: 30).padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 18)
                    }
                    ForEach(months) { month in
                        BlockTitle(title: month.name)
                        Block {
                            ForEach(month.items) { item in
                                if item.id != month.items.first?.id { Hair() }
                                MoneyRow(item: item) { removing = item }
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
            HStack(spacing: 10) {
                PanelButton(label: "I paid a fee", filled: false) { pit.page = .entry(.fee) }
                PanelButton(label: "I got paid", filled: false) { pit.page = .entry(.payout) }
            }
            .padding(.bottom, 4)
        }
        .confirmationDialog("Remove this?", isPresented: isRemoving, titleVisibility: .visible) {
            Button("Remove it", role: .destructive) {
                if let removing { pit.ledger.remove(removing) }
                removing = nil
            }
        }
    }

    private var isRemoving: Binding<Bool> {
        Binding {
            removing != nil
        } set: { isOpen in
            if !isOpen { removing = nil }
        }
    }

    private var sentence: [Phrase] {
        [
            .app("This year I’ve paid"), .mine(total(.fee).dollars),
            .app("in fees and been paid"), .mine(total(.payout).dollars + "."),
        ]
    }

    private func total(_ kind: Money.Kind) -> Int {
        thisYear.filter { $0.kind == kind }.reduce(0) { $0 + $1.amount }
    }
}

/// One fee or payout. Tapping it offers to remove it.
private struct MoneyRow: View {
    let item: Money
    let remove: () -> Void

    var body: some View {
        let isFee = item.kind == .fee
        let what = isFee ? "Fee" : "Payout"
        Button(action: remove) {
            ResultRow(
                name: item.account.isEmpty ? what : item.account,
                note: item.account.isEmpty ? item.day.short : "\(what), \(item.day.short)",
                result: (isFee ? -item.amount : item.amount).signedDollars
            )
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Offers to remove it")
    }
}
