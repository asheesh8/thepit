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
        Canvas { context, size in
            let labels = market.quarters.map { context.resolve(small($0)) }
            let widest = labels.map { $0.measure(in: size).width }.max() ?? 0
            // Everything is set out for a face 140 points from the middle to the edge, and shrinks on a narrow iPhone.
            let scale = min(1, (size.width / 2 - widest - 8) / 146)
            func point(_ part: Double, _ radius: CGFloat) -> CGPoint {
                let angle = part * 2 * .pi - .pi / 2
                return CGPoint(x: size.width / 2 + cos(angle) * radius * scale, y: size.height / 2 + sin(angle) * radius * scale)
            }
            func line(_ part: Double, from: CGFloat, to: CGFloat, _ color: Color, _ width: CGFloat) {
                context.stroke(Path { $0.move(to: point(part, from)); $0.addLine(to: point(part, to)) }, with: .color(color), lineWidth: width)
            }
            for tick in 0..<96 {
                let quarter = tick % 24 == 0, hour = tick % 4 == 0
                line(Double(tick) / 96, from: 140, to: quarter ? 127 : hour ? 131 : 135, hour ? .ink : .soft, quarter ? 2 : hour ? 1.2 : 0.8)
            }
            for (index, anchor) in [UnitPoint.bottom, .leading, .top, .trailing].enumerated() {
                context.draw(labels[index], at: point(Double(index) / 4, 146), anchor: anchor)
            }
            for session in Session.allCases {
                guard let bar = market.bar(session) else { continue }
                // London and New York overlap, so New York runs inside.
                let path = Path { $0.addArc(center: CGPoint(x: size.width / 2, y: size.height / 2), radius: (session == .newYork ? 103 : 117) * scale,
                                            startAngle: .degrees(bar.lowerBound * 360 - 90), endAngle: .degrees(bar.upperBound * 360 - 90), clockwise: false) }
                context.stroke(path, with: .color(session.isOpen(at: market.now) == nil ? .panelLine : .ink), lineWidth: 10 * scale)
            }
            for date in news {
                let middle = point(Market.part(date), 127)
                context.fill(Path(ellipseIn: CGRect(x: middle.x - 3.5, y: middle.y - 3.5, width: 7, height: 7)), with: .color(.ink))
            }
            if let hand = market.hand { line(hand, from: 146, to: 78, .mark, 2.5) }
        }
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

    private func small(_ text: String) -> Text { Text(text).font(.custom(PitFont.medium, fixedSize: 13)).foregroundStyle(Color.ink) }
}

/// The same day on one line.
struct SessionStrip: View {
    let market: Market

    var body: some View {
        Canvas { context, size in
            func x(_ part: Double) -> CGFloat { 2 + (size.width - 4) * part }
            func line(_ x: CGFloat, _ top: CGFloat, _ bottom: CGFloat, _ color: Color, _ width: CGFloat) {
                context.stroke(Path { $0.move(to: CGPoint(x: x, y: top)); $0.addLine(to: CGPoint(x: x, y: bottom)) }, with: .color(color), lineWidth: width)
            }
            func write(_ text: String, _ x: CGFloat, _ bottom: CGFloat, _ color: Color, bold: Bool = false, _ anchor: UnitPoint) {
                context.draw(Text(text).font(.custom(bold ? PitFont.bold : PitFont.medium, fixedSize: 13)).foregroundStyle(color), at: CGPoint(x: x, y: bottom), anchor: anchor)
            }
            for tick in 0...48 { line(x(Double(tick) / 48), 46, 46 + (tick % 12 == 0 ? 9 : tick % 2 == 0 ? 6 : 3.5), .soft, tick % 12 == 0 ? 1.4 : 0.8) }
            let quarters = market.quarters
            for index in 0...4 { write(quarters[index % 4], x(Double(index) / 4), 73, .soft, index == 0 ? .bottomLeading : index == 4 ? .bottomTrailing : .bottom) }
            for session in Session.allCases {
                guard let bar = market.bar(session) else { continue }
                let open = session.isOpen(at: market.now) != nil, inside = session == .newYork
                let left = x(bar.lowerBound), right = x(bar.upperBound), top: CGFloat = inside ? 17 : 33
                context.fill(Path(CGRect(x: left, y: top, width: right - left, height: 8)), with: .color(open ? .ink : .panelLine))
                // New York's name ends with its bar, clear of London's.
                write(session.rawValue, inside ? right : left, top - 1, open ? .ink : .soft, bold: open, inside ? .bottomTrailing : .bottomLeading)
            }
            if let hand = market.hand {
                let x = x(hand)
                line(x, 8, 54, .mark, 2)
                context.fill(Path { $0.addLines([CGPoint(x: x - 4, y: 4), CGPoint(x: x + 4, y: 4), CGPoint(x: x, y: 10)]); $0.closeSubpath() }, with: .color(.mark))
            }
        }
        .frame(height: 74)
    }
}
