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

/// Today's releases and sessions, on the trader's own clock.
struct MarketView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { _ in
            let market = Market(day: pit.day, now: Clock.now), today = Releases.on(pit.day)
            Screen {
                TopBar(left: pit.day.name) {
                    // The frame is inside the button, so all of it can be tapped and not only the word.
                    Button { pit.page = .tabs } label: {
                        Text("Done").frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
                    }
                    .buttonStyle(Pressed())
                }
            } content: {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Words(headline(market, today), size: 56).padding(.bottom, 22)
                        ForEach(today, id: \.kind) { release in
                            row(release.kind.name, market.time(release.at), release.kind.meaning + (release.at <= market.now ? " Already out." : ""), big: release.kind.isBig)
                        }
                        if Releases.knows(pit.day), let next = Releases.nextBig(after: pit.day, now: market.now) {
                            Rule()
                            Words([.app("Next big one:"), .mine("\(next.kind.midSentence), \(market.when(next.at)).")], size: 25).padding(.vertical, 14)
                        }
                        ForEach(Session.allCases, id: \.self) { session in
                            let hours = session.hours(in: pit.day)
                            row(session.rawValue, hours.map { "\(market.time($0.opens)) to \(market.time($0.closes))" } ?? "closed today", session.isOpen(at: market.now) == nil ? nil : "Open now.", big: session.isOpen(at: market.now) != nil)
                        }
                        Rule()
                        Text("News dates come from the US statistics offices and the Federal Reserve, checked January 1, 2027. They can move. Sessions are the stock exchange hours in Tokyo, London and New York. Times are on this iPhone’s clock.")
                            .font(.pitLabel(16)).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                    }
                    .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
                }
            } panel: {}
        }
    }

    private func headline(_ market: Market, _ today: [Release]) -> [Phrase] {
        guard Releases.knows(pit.day) else { return [.app("I don’t have news dates for"), .mine("this day.")] }
        let big = today.filter(\.kind.isBig)
        if let next = big.first(where: { $0.at > market.now }) { return [.mine(next.kind.name), .app("is \(market.when(next.at)).")] }
        if !big.isEmpty { return [.app("Today’s big news"), .mine("is out.")] }
        return [.app("There’s"), .mine("no big news"), .app("today.")]
    }

    private func row(_ name: String, _ value: String, _ detail: String?, big: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Rule()
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) { title(name, big).fixedSize(); Spacer(minLength: 12); Text(value).font(.pitLabel(17)).fixedSize() }
                VStack(alignment: .leading, spacing: 2) { title(name, big).fixedSize(horizontal: false, vertical: true); Text(value).font(.pitLabel(17)) }
            }
            .padding(.top, 10)
            if let detail { Text(detail).font(.pitLabel(16)).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.bottom, 12)
        .accessibilityElement(children: .combine)
    }

    private func title(_ name: String, _ big: Bool) -> some View {
        Text(name).font(.custom(big ? PitFont.bold : PitFont.regular, size: 26, relativeTo: .body)).tracking(-0.6)
    }
}
