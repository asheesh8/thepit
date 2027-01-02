import SwiftUI

extension TestTrade {
    /// "+2R", "−1R", "0R", or dollars when nobody said what was risked.
    var short: String {
        guard let multiple else { return result.map { Int($0.rounded()).signedDollars } ?? "no result" }
        return (multiple > 0 ? "+" : multiple < 0 ? "−" : "") + abs(multiple).inR
    }
}

/// One test, with room for what it taught.
struct TestPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @State private var note: String?

    var body: some View {
        if let test = pit.playbook.book.tests.first(where: { $0.id == id }) {
            Screen {
                BackBar(to: "Trades and tests", back: { leave(test) }) {
                    MoreMenu {
                        Button("Remove", role: .destructive) {
                            leave(test)
                            pit.playbook.remove(test: id)
                        }
                    }
                }
                PlaybookTitle(name: "One test", note: "On an old chart. It isn’t in my log.")
            } content: {
                PlaybookGround {
                    Block {
                        FactsRow(facts(test))
                        if note == nil {
                            Hair()
                            if test.note.isEmpty {
                                BlockRow(name: "Note", value: "Add") { note = "" }
                            } else {
                                BlockRow(name: "Note", value: test.note, style: .over) { note = test.note }
                            }
                        }
                    }
                }
            } panel: {
                if note != nil {
                    Typing(
                        label: "What did it teach me?",
                        text: Binding {
                            note ?? ""
                        } set: {
                            note = $0
                        }
                    )
                    Main(label: "Keep the note", carries: false) {
                        pit.playbook.edit(test: id) {
                            $0.note = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                        note = nil
                    }
                    .padding(.vertical, 12)
                    Rule(faint: true)
                }
            }
        } else {
            Color.paper.onAppear { pit.show(.strategies) }
        }
    }

    private func facts(_ test: TestTrade) -> [Fact] {
        let dollars = test.result.map { Int($0.rounded()).signedDollars }
        return [
            Fact(name: "Result", value: test.short),
            Fact(name: "Trade", value: "\(test.side.rawValue.capitalized) \(test.market)"),
            Fact(name: "In dollars", value: dollars ?? "–"),
        ]
    }

    private func leave(_ test: TestTrade) {
        if let id = test.strategy { pit.open(.record(id)) } else { pit.show(.strategies) }
    }
}
