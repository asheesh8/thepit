import SwiftUI

/// The futures day as a clock face: 6 PM in New York at the top, and once round is the whole day.
/// A bar for each session, dark while it's open. A red hand for now, and a dot for each of today's releases.
struct SessionClock: View {
    let market: Market
    let news: [Date]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(spacing: 0) {
            face
            // The ring has no room for large words, so they go under it.
            if type.isAccessibilitySize {
                Text(market.short).font(.pitLabel(16)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.bottom, 8)
            }
        }
        .foregroundStyle(Color.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(market.spoken)
        .accessibilityIdentifier("session clock")
    }

    private var face: some View {
        Canvas { context, size in draw(in: context, size: size) }
            .frame(height: 336)
            .overlay {
                VStack(spacing: 0) {
                    Text(market.clock).font(.pitBold(46)).tracking(-1.4)
                    if !type.isAccessibilitySize {
                        Text(market.short).font(.custom(PitFont.medium, fixedSize: 14)).foregroundStyle(Color.soft).multilineTextAlignment(.center)
                    }
                }
                .frame(width: 140)
            }
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        let labels = market.quarters.map { context.resolve(small($0)) }
        let widest: CGFloat = labels.map { $0.measure(in: size).width }.max() ?? 0
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        // Everything is set out for a face 140 points from the middle to the edge, and shrinks on a narrow iPhone.
        let scale: CGFloat = min(1, (center.x - widest - 8) / 146)
        func point(_ part: Double, _ radius: CGFloat) -> CGPoint {
            let angle: Double = part * 2 * Double.pi - Double.pi / 2
            let reach: CGFloat = radius * scale
            return CGPoint(x: center.x + CGFloat(cos(angle)) * reach, y: center.y + CGFloat(sin(angle)) * reach)
        }
        func line(_ part: Double, from: CGFloat, to: CGFloat, _ color: Color, _ width: CGFloat) {
            var path = Path()
            path.move(to: point(part, from))
            path.addLine(to: point(part, to))
            context.stroke(path, with: .color(color), lineWidth: width)
        }
        for tick in 0..<96 {
            let part = Double(tick) / 96
            if tick % 24 == 0 { line(part, from: 140, to: 127, .ink, 2) } else if tick % 4 == 0 { line(part, from: 140, to: 131, .ink, 1.2) } else { line(part, from: 140, to: 135, .soft, 0.8) }
        }
        let anchors: [UnitPoint] = [.bottom, .leading, .top, .trailing]
        for index in 0..<4 { context.draw(labels[index], at: point(Double(index) / 4, 146), anchor: anchors[index]) }
        for session in Session.allCases {
            guard let bar = market.bar(session) else { continue }
            // London and New York overlap, so New York runs inside.
            let radius: CGFloat = session == .newYork ? 103 : 117
            let start = Angle.degrees(bar.lowerBound * 360 - 90), end = Angle.degrees(bar.upperBound * 360 - 90)
            let color: Color = session.isOpen(at: market.now) == nil ? .panelLine : .ink
            var path = Path()
            path.addArc(center: center, radius: radius * scale, startAngle: start, endAngle: end, clockwise: false)
            context.stroke(path, with: .color(color), lineWidth: 10 * scale)
        }
        for date in news {
            let middle = point(Market.part(date), 127)
            context.fill(Path(ellipseIn: CGRect(x: middle.x - 3.5, y: middle.y - 3.5, width: 7, height: 7)), with: .color(.ink))
        }
        if let hand = market.hand { line(hand, from: 146, to: 78, .mark, 2.5) }
    }

    private func small(_ text: String) -> Text { Text(text).font(.custom(PitFont.medium, fixedSize: 13)).foregroundStyle(Color.ink) }
}

/// The same day on one line.
struct SessionStrip: View {
    let market: Market

    var body: some View {
        Canvas { context, size in draw(in: context, width: size.width) }.frame(height: 74)
    }

    private func draw(in context: GraphicsContext, width: CGFloat) {
        func x(_ part: Double) -> CGFloat { 2 + (width - 4) * CGFloat(part) }
        func line(_ x: CGFloat, _ top: CGFloat, _ bottom: CGFloat, _ color: Color, _ width: CGFloat) {
            var path = Path()
            path.move(to: CGPoint(x: x, y: top))
            path.addLine(to: CGPoint(x: x, y: bottom))
            context.stroke(path, with: .color(color), lineWidth: width)
        }
        func write(_ text: String, _ x: CGFloat, _ bottom: CGFloat, _ color: Color, bold: Bool = false, _ anchor: UnitPoint) {
            let words = Text(text).font(.custom(bold ? PitFont.bold : PitFont.medium, fixedSize: 13)).foregroundStyle(color)
            context.draw(words, at: CGPoint(x: x, y: bottom), anchor: anchor)
        }
        for tick in 0...48 {
            let place = x(Double(tick) / 48)
            if tick % 12 == 0 { line(place, 46, 55, .soft, 1.4) } else { line(place, 46, tick % 2 == 0 ? 52 : 49.5, .soft, 0.8) }
        }
        let quarters = market.quarters
        for index in 0...4 {
            let anchor: UnitPoint = index == 0 ? .bottomLeading : index == 4 ? .bottomTrailing : .bottom
            write(quarters[index % 4], x(Double(index) / 4), 73, .soft, anchor)
        }
        for session in Session.allCases {
            guard let bar = market.bar(session) else { continue }
            let open = session.isOpen(at: market.now) != nil
            let left = x(bar.lowerBound), right = x(bar.upperBound)
            let top: CGFloat = session == .newYork ? 17 : 33
            let fill: Color = open ? .ink : .panelLine, ink: Color = open ? .ink : .soft
            context.fill(Path(CGRect(x: left, y: top, width: right - left, height: 8)), with: .color(fill))
            // New York's name ends with its bar, clear of London's.
            if session == .newYork { write(session.rawValue, right, top - 1, ink, bold: open, .bottomTrailing) } else { write(session.rawValue, left, top - 1, ink, bold: open, .bottomLeading) }
        }
        if let hand = market.hand {
            let place = x(hand)
            line(place, 8, 54, .mark, 2)
            var tip = Path()
            tip.addLines([CGPoint(x: place - 4, y: 4), CGPoint(x: place + 4, y: 4), CGPoint(x: place, y: 10)])
            tip.closeSubpath()
            context.fill(tip, with: .color(.mark))
        }
    }
}
