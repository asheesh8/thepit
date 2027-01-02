import SwiftUI

/// Chooses which trades the Journal shows. Each row opens a short list where it stands.
struct ShowOnlyView: View {
    @Environment(Pit.self) private var pit

    private var found: [Trade] { pit.ledger.book.trades.filter(pit.tradeFilter.shows) }

    var body: some View {
        @Bindable var pit = pit
        Screen {
            BackBar(to: "Trades") {
                pit.show(.trades)
            } trailing: {
                if pit.tradeFilter.isOn {
                    Button("Show every trade") { pit.showEveryTrade() }.buttonStyle(Reach(.trailing))
                }
            }
            PageTitle(text: "Show only")
        } content: {
            ScrollView {
                Block {
                    ChoiceRow(
                        name: "In the plan?",
                        choices: [true, false].map { ($0, TradeFilter.planWords($0)) },
                        chosen: $pit.tradeFilter.inPlan
                    )
                    Hair()
                    ChoiceRow(
                        name: "Session",
                        choices: Session.allCases.map { ($0, $0.rawValue) },
                        chosen: $pit.tradeFilter.session
                    )
                    Hair()
                    ChoiceRow(
                        name: "Strategy",
                        choices: pit.playbook.book.strategies.map { ($0.id, $0.name) },
                        chosen: $pit.tradeFilter.strategy
                    )
                    Hair()
                    ChoiceRow(
                        name: "Account",
                        choices: pit.ledger.book.accounts.map { ($0.id, $0.name) },
                        chosen: $pit.tradeFilter.account
                    )
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
            PanelButton(label: showLabel) { pit.show(.trades) }
                .disabled(found.isEmpty)
                .opacity(found.isEmpty ? 0.5 : 1)
                .padding(.bottom, 4)
        }
    }

    /// "Show 7 trades, −$460"
    private var showLabel: String {
        found.isEmpty ? "No trades like that" : "Show \(found.count.of("trade")), \(found.net.signedDollars)"
    }
}

/// A row that opens a short list of choices, "Any" first.
private struct ChoiceRow<Value: Hashable>: View {
    let name: String
    let choices: [(value: Value, words: String)]
    @Binding var chosen: Value?

    var body: some View {
        Menu {
            Picker(name, selection: $chosen) {
                Text("Any").tag(Value?.none)
                ForEach(choices, id: \.value) { choice in
                    Text(choice.words).tag(Value?.some(choice.value))
                }
            }
        } label: {
            BlockRow(name: name, value: chosenWords, opens: true)
        }
        .foregroundStyle(Color.ink)
        .disabled(choices.isEmpty)
        .accessibilityLabel("\(name), \(chosenWords)")
    }

    private var chosenWords: String {
        guard !choices.isEmpty else { return "None yet" }
        return choices.first { $0.value == chosen }?.words ?? "Any"
    }
}
