import SwiftUI

/// Where the answers live, and how to take them or delete them.
struct AboutView: View {
    @Environment(Pit.self) private var pit
    @State private var erasing = false
    @State private var working = false
    @State private var failed = false

    private struct Copy: Encodable {
        var checkIns: [CheckIn]
        var book: Ledger.Book
        var strategies: [Strategy]
        var tests: [TestTrade]
        var writeUps: [WriteUp]
        var pitBoss: [String: PitBoss.Critique]
    }

    private var copy: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let copy = Copy(
            checkIns: pit.store.signed,
            book: pit.ledger.book,
            strategies: pit.playbook.book.strategies,
            tests: pit.playbook.book.tests,
            writeUps: pit.playbook.book.writeUps,
            pitBoss: pit.boss.critiques
        )
        return (try? encoder.encode(copy)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    private var goes: String {
        "Every check-in, trade, account, strategy and note, from this iPhone"
            + (pit.sync.isOn ? " and from my \(Bundle.main.appName) account." : ".")
    }
    private var stays: String {
        if pit.sync.isOn { return "What I shared or wrote on the website, until I delete it there." }
        if pit.sync.known != nil { return "The copy in my \(Bundle.main.appName) account, because I’m signed out." }
        return
            "Nothing. \(Bundle.main.appName) has no copy to bring back. An older backup of this iPhone could still have one."
    }

    /// The account goes first. If it can't be reached, this iPhone keeps everything too.
    private func erase() {
        guard !working else { return }
        working = true
        Task {
            if await pit.sync.erase() {
                pit.erase()
            } else {
                failed = true
                erasing = false
            }
            working = false
        }
    }

    var body: some View {
        if erasing {
            DeletePage(title: "Delete my data", goes: goes, stays: stays, cancel: { erasing = false }, done: erase)
        } else {
            Screen {
                TopBar(left: "My data") { Button("Done") { pit.page = .accountAndData }.buttonStyle(Reach(.trailing)) }
            } content: {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if failed {
                            Words([.mine("Couldn’t reach \(Bundle.main.appName), so nothing was deleted.")], size: 25)
                        }
                        if pit.sync.isOn {
                            Words([.app("What I write is on this iPhone"), .mine("and in my account.")], size: 62)
                        } else {
                            Words([.app("What I write"), .mine("is on this iPhone.")], size: 62)
                            Words(
                                [
                                    .app(
                                        "My sleep, my mood, my arguments and my trades aren’t sent to \(Bundle.main.appName), and they never reach the feed. If this iPhone backs up to iCloud or a computer, the journal is in that backup too. Without a backup, losing this iPhone loses the journal."
                                    )
                                ],
                                size: 25
                            )
                        }
                        if pit.boss.hasAgreed {
                            Words(
                                [
                                    .app(
                                        "When I ask Pit Boss, the words it shows me go to \(Bundle.main.appName) and to Claude, an AI made by Anthropic. Its answers are only on this iPhone."
                                    )
                                ],
                                size: 25
                            )
                        }
                        Words(
                            [.app("\(Bundle.main.appName) is a journal. It places no trades and gives no advice.")],
                            size: 25
                        )
                    }
                    .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
                }
            } panel: {
                HStack {
                    ShareLink(item: copy) { Text("Save a copy").font(.pitBold(20)).frame(minHeight: 50) }
                    Spacer()
                    Plain(label: "Delete everything") { erasing = true }
                }
                Rule(faint: true)
            }
        }
    }
}
