import SwiftUI

/// The line on Today. Tapping it opens the day's news.
struct MarketLine: View {
    let text: String
    @Environment(Pit.self) private var pit

    var body: some View {
        Button { pit.page = .market } label: {
            Words([.app(text)], size: 19).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        // The 44 points to tap reach into the space around the line, so it takes no more room than its words.
        .padding(.vertical, -10)
        .accessibilityLabel(text)
        .accessibilityHint("Opens today’s news")
        .accessibilityIdentifier("market")
    }
}

/// One small line in the check-in, only when a big release is still ahead.
struct MarketWarning: View {
    let day: TradingDay

    var body: some View {
        if let warning = Market(day: day, now: Clock.now).warning {
            Text(warning)
                .font(.pitLabel(18))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
                // Comes in with the answers, so it isn't there while the last answer is still flying past.
                .modifier(Arrives(part: .tray))
                .accessibilityIdentifier("market warning")
        }
    }
}

/// The sessions on one line, for the new Today, inside a block. Big news within the hour takes its place.
/// It looks at the clock by itself, so nothing around it is drawn again.
struct MarketRow: View {
    let day: TradingDay
    @Environment(Pit.self) private var pit
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { _ in
            let market = Market(day: day, now: Clock.now)
            Group {
                if market.urgent != nil || type.isAccessibilitySize {
                    BlockRow(name: "News and sessions", value: market.row, style: .over, action: open)
                } else {
                    Button(action: open) { SessionStrip(market: market).padding(.horizontal, 14).padding(.vertical, 9).contentShape(Rectangle()) }
                        .buttonStyle(Pressed())
                        .accessibilityLabel("News and sessions. \(market.stripSpoken)")
                }
            }
            .accessibilityIdentifier("market")
        }
    }

    private func open() { pit.page = .market }
}

/// Today's releases, the next big ones and the sessions, on the trader's own clock.
struct MarketView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        Screen {
            VStack(spacing: 0) {
                BackBar(to: pit.tab.rawValue) { pit.page = .tabs } trailing: { EmptyView() }
                TitleBar(title: "News and sessions") { EmptyView() }
                Hair()
            }
        } content: {
            ScrollView {
                TimelineView(.periodic(from: .now, by: 20)) { _ in
                    blocks(Market(day: pit.day, now: Clock.now))
                }
            }
            .background(Color.ground)
        } panel: {}
    }

    private func blocks(_ market: Market) -> some View {
        let today = Releases.on(pit.day), next = Releases.nextBigDay(after: pit.day, now: market.now)
        return VStack(alignment: .leading, spacing: 12) {
            Block {
                SessionClock(market: market, news: today.map(\.at)).padding(.vertical, 8)
                Hair()
                FactsRow(Session.allCases.map { Fact(name: $0.rawValue, value: market.fact($0)) })
            }
            BlockTitle(title: market.dayName)
            Block {
                if today.isEmpty { BlockRow(name: Releases.knows(pit.day) ? "Nothing on the news lists." : "I don’t have news dates for this day.") }
                ForEach(today, id: \.kind) { release in
                    if release.kind != today.first?.kind { Hair() }
                    TimeRow(time: market.time(release.at), name: release.kind.name,
                            detail: (release.kind.isBig ? "Big news. " : "") + release.kind.meaning + (release.at <= market.now ? " Already out." : ""))
                }
                if Releases.knows(pit.day), let first = next.first {
                    Hair()
                    TimeRow(time: market.date(first.at), name: first.kind.name, detail: market.nextDetail(next))
                }
            }
            Text("News dates come from the US statistics offices and the Federal Reserve, checked January 1, 2027. They can move. Sessions are the stock exchange hours in Tokyo, London and New York. Times are on this iPhone’s clock.")
                .font(.pitLabel(15)).foregroundStyle(Color.soft)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 26)
        }
        .padding(.top, 12).padding(.bottom, 24)
    }
}

/// A time on the left, so times line up, and what happens then. At the largest text the time goes on top.
private struct TimeRow: View {
    let time: String
    let name: String
    let detail: String
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 0))
        layout {
            Text(time).font(.pitButton(17)).lineLimit(1).minimumScaleFactor(0.8).frame(width: type.isAccessibilitySize ? nil : 88, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.pitButton(19)).tracking(-0.2)
                Text(detail).font(.pitLabel(16)).foregroundStyle(Color.soft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14).padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}
