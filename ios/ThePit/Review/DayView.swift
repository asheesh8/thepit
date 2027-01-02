import SwiftUI

/// One day: what I said in the morning, beside what I did.
struct DayView: View {
    let day: TradingDay
    @Environment(Pit.self) private var pit

    private var closing: Closing? { pit.ledger.closing(day) }
    private var checkIn: CheckIn? { pit.checkIn(on: day) }
    private var trades: [Trade] { pit.ledger.trades(on: day) }

    private var lines: [SaidAndDid] {
        SaidAndDid.lines(
            checkIn: checkIn,
            closing: closing,
            trades: trades,
            minutesAway: pit.ledger.minutesAway(on: day)
        )
    }

    /// The date, unless it was this week, and whether the day was left open.
    private var note: String? {
        let date = pit.day.week.contains(day) ? nil : day.short
        let open = closing != nil ? nil : day == pit.day ? "still open" : "never closed"
        let parts = [date, open].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    var body: some View {
        Screen {
            BackBar(to: pit.name(of: pit.waysBack.fromDay)) {
                pit.page = pit.waysBack.fromDay
            } trailing: {
            }
            PageTitle(text: day.name, note: note)
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    Block { SaidAndDidTable(lines: lines) }
                    rows
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
            if pit.unclosed == day {
                PanelButton(label: "Close \(day.name)") { pit.page = .close(day) }.padding(.bottom, 4)
            } else {
                BossButton(subject: .day(day))
            }
        }
    }

    @ViewBuilder private var rows: some View {
        if !trades.isEmpty || checkIn != nil || closing != nil {
            Block {
                if !trades.isEmpty {
                    BlockRow(name: trades.count.of("trade"), value: trades.net.signedDollars) {
                        pit.page = .dayTrades(day)
                    }
                }
                if checkIn != nil {
                    if !trades.isEmpty { Hair() }
                    BlockRow(name: "My check-in") { pit.page = .signed(day) }
                }
                if closing != nil {
                    if !trades.isEmpty || checkIn != nil { Hair() }
                    BlockRow(name: "How I closed it") { pit.page = .closed(day) }
                }
            }
        }
    }
}

/// Two columns. At the largest text sizes, what I did goes under what I said.
private struct SaidAndDidTable: View {
    let lines: [SaidAndDid]
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if !textSize.isAccessibilitySize {
            HStack(spacing: 0) {
                Text("What I said").padding(.horizontal, 14).frame(maxWidth: .infinity, alignment: .leading)
                Text("What I did").padding(.horizontal, 14).frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.pitLabel(16)).foregroundStyle(Color.soft)
            .padding(.vertical, 11)
        }
        ForEach(lines) { line in
            if line != lines.first || !textSize.isAccessibilitySize { Hair() }
            row(line)
        }
    }

    private func row(_ line: SaidAndDid) -> some View {
        let layout =
            textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            Text(line.said)
                .font(.custom(PitFont.regular, size: 20, relativeTo: .body))
                .padding(.horizontal, 14).frame(maxWidth: .infinity, alignment: .leading)
            Text(line.did)
                .font(.pitButton(20))
                .foregroundStyle(line.broke ? Color.mark : .ink)
                .padding(.horizontal, 14).frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 10)
        .frame(minHeight: 74)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("I said: \(line.said). I did: \(line.did).")
    }
}
