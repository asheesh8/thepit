import SwiftUI

/// The News and sessions page: the session clock, today's releases, and the next big one.
struct MarketView: View {
    @Environment(Pit.self) private var pit

    private static let sources = """
        News dates come from the US statistics offices and the Federal Reserve, checked January 1, 2027. \
        They can move. Sessions are the stock exchange hours in Tokyo, London and New York. \
        Times are on this iPhone’s clock.
        """

    var body: some View {
        Screen {
            VStack(spacing: 0) {
                BackBar(to: pit.tab.rawValue, back: goBack) { EmptyView() }
                TitleBar(title: "News and sessions") { EmptyView() }
                Hair()
            }
        } content: {
            ScrollView {
                TimelineView(.periodic(from: .now, by: 20)) { _ in
                    page(Market(day: pit.day, now: Clock.now))
                }
            }
            .background(Color.ground)
        } panel: {}
    }

    private func goBack() {
        pit.page = .tabs
    }

    private func page(_ market: Market) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sessions(market)
            BlockTitle(title: pit.day.nameAndDate)
            news(market)
            Text(Self.sources)
                .font(.pitLabel(15))
                .foregroundStyle(Color.soft)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 26)
        }
        .padding(.top, 12)
        .padding(.bottom, 24)
    }

    private func sessions(_ market: Market) -> some View {
        Block {
            SessionClock(market: market)
                .padding(.vertical, 8)
            Hair()
            FactsRow(Session.allCases.map { session in
                Fact(name: session.rawValue, value: market.hoursInWords(session))
            })
        }
    }

    private func news(_ market: Market) -> some View {
        let today = Releases.on(pit.day)
        let nextBigOnes = Releases.nextBigDay(after: pit.day, now: market.now)
        return Block {
            if today.isEmpty { BlockRow(name: nothingToday) }
            ForEach(today, id: \.kind) { release in
                if release != today.first { Hair() }
                ReleaseRow(
                    when: market.clock.time(release.at),
                    name: release.kind.name,
                    detail: detail(release, market)
                )
            }
            if let next = nextBigOnes.first {
                Hair()
                ReleaseRow(
                    when: market.clock.shortDate(next.at),
                    name: next.kind.name,
                    detail: market.describeNextBigOne(nextBigOnes)
                )
            }
        }
    }

    private var nothingToday: String {
        Releases.knows(pit.day) ? "Nothing on the news lists." : "I don’t have news dates for this day."
    }

    private func detail(_ release: Release, _ market: Market) -> String {
        var sentences = [release.kind.meaning]
        if release.kind.isBig { sentences.insert("Big news.", at: 0) }
        if release.at <= market.now { sentences.append("Already out.") }
        return sentences.joined(separator: " ")
    }
}

/// When it comes out on the left, so the times line up, and what it is on the right.
private struct ReleaseRow: View {
    let when: String
    let name: String
    let detail: String

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        layout {
            Text(when)
                .font(.pitButton(17))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: textSize.isAccessibilitySize ? nil : 88, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.pitButton(19))
                    .tracking(-0.2)
                Text(detail)
                    .font(.pitLabel(16))
                    .foregroundStyle(Color.soft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }

    /// At the largest text sizes the time goes on top, because there is no room beside it.
    private var layout: AnyLayout {
        if textSize.isAccessibilitySize {
            AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
        } else {
            AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 0))
        }
    }
}
