import SwiftUI

/// The same day as `SessionClock`, on one line: the hours along the bottom, a bar for each session, and a red now.
struct SessionStrip: View {
    let market: Market

    private var scale: FuturesDayScale { FuturesDayScale(day: market.day) }

    var body: some View {
        Canvas { context, size in
            let line = Line(width: size.width)
            drawTicks(on: line, in: context)
            drawHours(on: line, in: context)
            drawSessions(on: line, in: context)
            drawNow(on: line, in: context)
        }
        .frame(height: 74)
    }

    /// Turns a place in the day into a distance from the left.
    private struct Line {
        let width: CGFloat

        func x(_ position: Double) -> CGFloat {
            // Two points at each end, so the first and last ticks aren't cut in half.
            2 + (width - 4) * CGFloat(position)
        }

        func upright(_ position: Double, from top: CGFloat, to bottom: CGFloat) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: x(position), y: top))
            path.addLine(to: CGPoint(x: x(position), y: bottom))
            return path
        }
    }

    /// One tick every half hour, longer on the hour, longest every six hours.
    private func drawTicks(on line: Line, in context: GraphicsContext) {
        for halfHour in 0...48 {
            let position = Double(halfHour) / 48
            if halfHour % 12 == 0 {
                context.stroke(line.upright(position, from: 46, to: 55), with: .color(.soft), lineWidth: 1.4)
            } else {
                let bottom: CGFloat = halfHour % 2 == 0 ? 52 : 49.5
                context.stroke(line.upright(position, from: 46, to: bottom), with: .color(.soft), lineWidth: 0.8)
            }
        }
    }

    private func drawHours(on line: Line, in context: GraphicsContext) {
        let hours = scale.quarters.map(market.clock.hour)
        guard let first = hours.first else { return }
        // The day ends at the hour it began.
        for (index, hour) in (hours + [first]).enumerated() {
            let anchor: UnitPoint = switch index {
            case 0: .bottomLeading
            case hours.count: .bottomTrailing
            default: .bottom
            }
            let place = CGPoint(x: line.x(Double(index) / 4), y: 73)
            context.draw(label(hour, color: .soft), at: place, anchor: anchor)
        }
    }

    private func drawSessions(on line: Line, in context: GraphicsContext) {
        for session in Session.allCases {
            guard let range = scale.range(of: session) else { continue }
            let isOpen = session.openHours(at: market.now) != nil
            let left = line.x(range.lowerBound)
            let right = line.x(range.upperBound)
            // New York overlaps London, so it sits higher, and its name ends with its bar, clear of London's.
            let isNewYork = session == .newYork
            let top: CGFloat = isNewYork ? 17 : 33

            let bar = CGRect(x: left, y: top, width: right - left, height: 8)
            context.fill(Path(bar), with: .color(isOpen ? .ink : .panelLine))

            let name = label(session.rawValue, color: isOpen ? .ink : .soft, isBold: isOpen)
            let place = CGPoint(x: isNewYork ? right : left, y: top - 1)
            context.draw(name, at: place, anchor: isNewYork ? .bottomTrailing : .bottomLeading)
        }
    }

    private func drawNow(on line: Line, in context: GraphicsContext) {
        guard let now = scale.positionOfNow(market.now) else { return }
        context.stroke(line.upright(now, from: 8, to: 54), with: .color(.mark), lineWidth: 2)

        let x = line.x(now)
        var pointer = Path()
        pointer.addLines([CGPoint(x: x - 4, y: 4), CGPoint(x: x + 4, y: 4), CGPoint(x: x, y: 10)])
        pointer.closeSubpath()
        context.fill(pointer, with: .color(.mark))
    }

    private func label(_ text: String, color: Color, isBold: Bool = false) -> Text {
        Text(text)
            .font(.custom(isBold ? PitFont.bold : PitFont.medium, fixedSize: 13))
            .foregroundStyle(color)
    }
}
