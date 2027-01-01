import SwiftUI

/// The futures day as a clock face: 6 PM in New York is at the top, and once round is the whole day.
/// Each session is an arc, dark while it's open. The red hand is now, and each dot is one of today's releases.
/// Tapping an arc shows that session's hours in the middle.
struct SessionClock: View {
    let market: Market

    @State private var tapped: Session?
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(spacing: 0) {
            SessionClockFace(market: market, tap: choose)
                .frame(height: 336)
                .overlay { middle.allowsHitTesting(false) }
            // The ring has no room for large words, so they go under it.
            if textSize.isAccessibilitySize {
                Text(words)
                    .font(.pitLabel(16))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
            }
        }
        .foregroundStyle(Color.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(market.spokenClock)
        .accessibilityValue(tapped.map(market.wholeHours) ?? "")
        .accessibilityIdentifier("session clock")
    }

    /// The countdown, or the hours of the session that was tapped.
    private var words: String {
        tapped.map(market.shortHours) ?? market.shortCountdown
    }

    /// A second tap on the same arc, or one beside the arcs, brings the countdown back.
    private func choose(_ session: Session?) {
        tapped = session == tapped ? nil : session
    }

    private var middle: some View {
        VStack(spacing: 0) {
            time
            if !textSize.isAccessibilitySize {
                Text(words)
                    .font(.custom(PitFont.medium, fixedSize: 14))
                    .foregroundStyle(Color.soft)
                    .multilineTextAlignment(.center)
                    .frame(width: 140)
            }
        }
    }

    private var time: some View {
        let now = market.clock.timeNow
        return HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(now.digits)
                .font(.pitBold(46))
                .tracking(-1.4)
            if let amOrPM = now.amOrPM {
                Text(amOrPM)
                    .font(.custom(PitFont.medium, fixedSize: 14))
            }
        }
        .lineLimit(1)
        .fixedSize()
    }
}

/// The ring, without its words in the middle.
private struct SessionClockFace: View {
    let market: Market
    /// Called with the session whose arc was tapped, or nil for a tap beside the arcs.
    let tap: (Session?) -> Void

    private var scale: FuturesDayScale { FuturesDayScale(day: market.day) }

    var body: some View {
        GeometryReader { geometry in
            let ring = SessionRing(size: geometry.size, hourLabels: hourLabels)
            Canvas { context, _ in
                drawTicks(on: ring, in: context)
                drawHours(on: ring, in: context)
                drawSessions(on: ring, in: context)
                drawNews(on: ring, in: context)
                drawNow(on: ring, in: context)
            }
            .contentShape(Rectangle())
            .onTapGesture { place in
                tap(ring.session(at: place, on: scale))
            }
        }
    }

    private var hourLabels: [String] {
        scale.quarters.map(market.clock.hour)
    }

    /// One tick an hour, longer at the four hours that are written out.
    private func drawTicks(on ring: SessionRing, in context: GraphicsContext) {
        for hour in 0..<24 {
            let isWrittenOut = hour % 6 == 0
            let tick = ring.spoke(Double(hour) / 24, from: isWrittenOut ? 127 : 131, to: 140)
            context.stroke(tick, with: .color(.ink), lineWidth: isWrittenOut ? 2 : 1.2)
        }
    }

    private func drawHours(on ring: SessionRing, in context: GraphicsContext) {
        // Top, right, bottom and left. Each label grows away from the ring.
        let anchors: [UnitPoint] = [.bottom, .leading, .top, .trailing]
        for (index, hour) in hourLabels.enumerated() {
            let label = Text(hour)
                .font(.custom(PitFont.medium, fixedSize: SessionRing.labelSize))
                .foregroundStyle(Color.ink)
            let place = ring.point(Double(index) / 4, distance: SessionRing.labelDistance)
            context.draw(label, at: place, anchor: anchors[index])
        }
    }

    private func drawSessions(on ring: SessionRing, in context: GraphicsContext) {
        for session in Session.allCases {
            guard let range = scale.range(of: session) else { continue }
            let distance = SessionRing.distance(of: session)
            let isOpen = session.openHours(at: market.now) != nil
            var bar = Path()
            bar.addArc(
                center: ring.center,
                radius: distance * ring.shrink,
                startAngle: ring.angle(range.lowerBound),
                endAngle: ring.angle(range.upperBound),
                clockwise: false
            )
            context.stroke(bar, with: .color(isOpen ? .ink : .panelLine), lineWidth: 10 * ring.shrink)
        }
    }

    private func drawNews(on ring: SessionRing, in context: GraphicsContext) {
        for release in Releases.on(market.day) {
            let middle = ring.point(scale.position(of: release.at), distance: 127)
            let dot = CGRect(x: middle.x - 3.5, y: middle.y - 3.5, width: 7, height: 7)
            context.fill(Path(ellipseIn: dot), with: .color(.ink))
        }
    }

    private func drawNow(on ring: SessionRing, in context: GraphicsContext) {
        guard let now = scale.positionOfNow(market.now) else { return }
        // It starts just inside the inner arc, which keeps it clear of the time in the middle.
        context.stroke(ring.spoke(now, from: 94, to: 146), with: .color(.mark), lineWidth: 2.5)
    }
}
