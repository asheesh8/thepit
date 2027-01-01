import SwiftUI

extension Website.Entry {
    /// Money first, the same as in the log. Some trades on the website have none written down.
    var amount: String { result.map(\.signedDollars) ?? "No result" }

    var what: String {
        let side = direction.lowercased() == "short" ? "Short" : direction.lowercased() == "long" ? "Long" : ""
        let words = [side, symbol.trimmingCharacters(in: .whitespaces)].filter { !$0.isEmpty }.joined(separator: " ")
        return words.isEmpty ? "A trade." : words + "."
    }
}

/// A trade written on the website, in the log. Thin where the trades logged here are bold, because it doesn't count toward the day's stop.
struct WebsiteRow: View {
    let entry: Website.Entry
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(spacing: 0) {
                Rule()
                HStack(alignment: .top, spacing: 14) {
                    Text(entry.amount)
                        .font(.custom(PitFont.regular, fixedSize: 36)).tracking(-1.6).lineLimit(1).minimumScaleFactor(0.5)
                        .frame(width: 124, height: 36, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Words([.app(entry.what), .app("From the website.")], size: 19)
                        if !entry.reflection.isEmpty { Text(entry.reflection).font(.pitLabel(15)).lineLimit(2).multilineTextAlignment(.leading) }
                    }
                    .padding(.top, 8)
                }
                .padding(.top, 9).padding(.bottom, 13)
            }
            .padding(.horizontal, 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.amount). \(entry.what) From the website.")
        .accessibilityAddTraits(.isButton)
    }
}

/// Read here, changed there.
struct WebsiteTradeView: View {
    let id: UUID
    @Environment(Pit.self) private var pit

    var body: some View {
        if let entry = pit.sync.website.trades(besides: pit.ledger.book.trades).first(where: { $0.id == id }) {
            Screen {
                BackBar(to: pit.under) { pit.page = .tabs } trailing: {
                    Text("\(entry.day.name), \(entry.at.formatted(date: .omitted, time: .shortened))").font(.pitLabel(15)).foregroundStyle(Color.soft)
                }
            } content: {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Words([.mine(entry.amount + (entry.result == nil ? "." : "")), .app(entry.what)], size: 50)
                        if !entry.reflection.isEmpty { Rule(); Text(entry.reflection).font(.custom(PitFont.regular, size: 24, relativeTo: .body)).textSelection(.enabled) }
                        Text("Written on the website, so it’s changed there. It doesn’t count toward my stop or my patterns here.").font(.pitLabel(16)).foregroundStyle(Color.soft)
                    }
                    .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
                }
            } panel: {}
        } else {
            Color.paper.onAppear { pit.page = .tabs }
        }
    }
}

/// The rules pinned on the website.
struct PinnedView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        Screen {
            BackBar(to: "Settings") { pit.page = .settings } trailing: { EmptyView() }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("My rules").font(.pitButton(34)).tracking(-1).accessibilityAddTraits(.isHeader)
                    ForEach(pit.sync.website.rules) { rule in
                        Rule()
                        Words([.mine(rule.body)], size: 32)
                    }
                    Rule()
                    Text("Pinned on the website, and changed there.").font(.pitLabel(16)).foregroundStyle(Color.soft)
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {}
    }
}
