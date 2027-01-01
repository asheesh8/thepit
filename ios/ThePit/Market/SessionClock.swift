import SwiftUI

/// The futures day as a clock face: 6 PM in New York is at the top, and once round is the whole day.
/// Each session is a bar, dark while it's open. The red hand is now, and each dot is one of today's releases.
struct SessionClock: View {
    let market: Market

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(spacing: 0) {
            SessionClockFace(market: market)
                .frame(height: 336)
                .overlay { middle }
            // The ring has no room for large words, so they go under it.
            if textSize.isAccessibilitySize {
                Text(market.shortCountdown)
                    .font(.pitLabel(16))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
            }
        }
        .foregroundStyle(Color.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(market.spokenCountdown)
        .accessibilityIdentifier("session clock")
    }

    private var middle: some View {
        VStack(spacing: 0) {
            Text(market.clock.timeNow)
                .font(.pitBold(46))
                .tracking(-1.4)
            if !textSize.isAccessibilitySize {
                Text(market.shortCountdown)
                    .font(.custom(PitFont.medium, fixedSize: 14))
                    .foregroundStyle(Color.soft)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(width: 140)
    }
}

/// The ring, without its words in the middle.
private struct SessionClockFace: View {
    let market: Market

    private var scale: FuturesDayScale { FuturesDayScale(day: market.day) }

    var body: some View {
        Canvas { context, size in
            let hourLabels = scale.quarters.map { hour in context.resolve(label(market.clock.hour(hour))) }
            let widestLabel = hourLabels.map { $0.measure(in: size).width }.max() ?? 0
            let ring = Ring(size: size, widestLabel: widestLabel)

            drawTicks(on: ring, in: context)
            draw(hourLabels, on: ring, in: context)
            drawSessions(on: ring, in: context)
            drawNews(on: ring, in: context)
            drawNow(on: ring, in: context)
        }
    }

    /// Turns a place in the day and a distance from the middle into a point.
    /// Distances are written for a ring of 140 points, and shrink together on a narrow iPhone.
    private struct Ring {
        static let labelDistance: CGFloat = 146

        let center: CGPoint
        let shrink: CGFloat

        init(size: CGSize, widestLabel: CGFloat) {
            center = CGPoint(x: size.width / 2, y: size.height / 2)
            // The hours at the left and right need room between the ring and the block's edge.
            let roomForRing = size.width / 2 - widestLabel - 8
            shrink = min(1, roomForRing / Self.labelDistance)
        }

        func angle(_ position: Double) -> Angle {
            .degrees(position * 360 - 90)
        }

        func point(_ position: Double, distance: CGFloat) -> CGPoint {
            let radians = angle(position).radians
            let reach = distance * shrink
            return CGPoint(x: center.x + CGFloat(cos(radians)) * reach, y: center.y + CGFloat(sin(radians)) * reach)
        }

        func spoke(_ position: Double, from inner: CGFloat, to outer: CGFloat) -> Path {
            var path = Path()
            path.move(to: point(position, distance: inner))
            path.addLine(to: point(position, distance: outer))
            return path
        }
    }

    private func label(_ text: String) -> Text {
        Text(text)
            .font(.custom(PitFont.medium, fixedSize: 13))
            .foregroundStyle(Color.ink)
    }

    /// One tick every 15 minutes, longer on the hour, longest every six hours.
    private func drawTicks(on ring: Ring, in context: GraphicsContext) {
        for quarterHour in 0..<96 {
            let position = Double(quarterHour) / 96
            if quarterHour % 24 == 0 {
                context.stroke(ring.spoke(position, from: 127, to: 140), with: .color(.ink), lineWidth: 2)
            } else if quarterHour % 4 == 0 {
                context.stroke(ring.spoke(position, from: 131, to: 140), with: .color(.ink), lineWidth: 1.2)
            } else {
                context.stroke(ring.spoke(position, from: 135, to: 140), with: .color(.soft), lineWidth: 0.8)
            }
        }
    }

    private func draw(_ hourLabels: [GraphicsContext.ResolvedText], on ring: Ring, in context: GraphicsContext) {
        // Top, right, bottom and left. Each label grows away from the ring.
        let anchors: [UnitPoint] = [.bottom, .leading, .top, .trailing]
        for (index, label) in hourLabels.enumerated() {
            let place = ring.point(Double(index) / 4, distance: Ring.labelDistance)
            context.draw(label, at: place, anchor: anchors[index])
        }
    }

    private func drawSessions(on ring: Ring, in context: GraphicsContext) {
        for session in Session.allCases {
            guard let range = scale.range(of: session) else { continue }
            // London and New York overlap, so New York runs inside.
            let distance: CGFloat = session == .newYork ? 103 : 117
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

    private func drawNews(on ring: Ring, in context: GraphicsContext) {
        for release in Releases.on(market.day) {
            let middle = ring.point(scale.position(of: release.at), distance: 127)
            let dot = CGRect(x: middle.x - 3.5, y: middle.y - 3.5, width: 7, height: 7)
            context.fill(Path(ellipseIn: dot), with: .color(.ink))
        }
    }

    private func drawNow(on ring: Ring, in context: GraphicsContext) {
        guard let now = scale.positionOfNow(market.now) else { return }
        context.stroke(ring.spoke(now, from: 78, to: 146), with: .color(.mark), lineWidth: 2.5)
    }
}
