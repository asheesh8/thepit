import SwiftUI

/// Today's stop drawn to scale: what is left in ink, what is gone in red, and where I stand.
struct LimitRuler: View {
    /// The most I signed I would lose today.
    let stop: Int
    /// What I can still lose.
    let left: Int

    var body: some View {
        Canvas { context, size in
            let scale = RulerScale(stop: stop, width: size.width)
            drawTicks(in: context, scale)
            if left < stop { drawPointer(in: context, at: scale.x(left)) }
        }
        .frame(height: 28)
        .accessibilityElement()
        .accessibilityLabel("\(left.dollars) left of the \(stop.dollars) I can lose today")
    }

    private func drawTicks(in context: GraphicsContext, _ scale: RulerScale) {
        for (index, dollars) in scale.ticks.enumerated() {
            let isLong = index % 4 == 0
            var tick = Path()
            tick.move(to: CGPoint(x: scale.x(dollars), y: 12))
            tick.addLine(to: CGPoint(x: scale.x(dollars), y: isLong ? 27 : 20))
            let color = dollars > left ? Color.mark : .ink
            context.stroke(tick, with: .color(color), lineWidth: isLong ? 1.6 : 1)
        }
    }

    private func drawPointer(in context: GraphicsContext, at now: CGFloat) {
        var arrow = Path()
        arrow.move(to: CGPoint(x: now - 5, y: 0))
        arrow.addLine(to: CGPoint(x: now + 5, y: 0))
        arrow.addLine(to: CGPoint(x: now, y: 8))
        arrow.closeSubpath()
        context.fill(arrow, with: .color(.ink))
    }
}

/// Where each dollar amount stands on a ruler.
struct RulerScale {
    let stop: Int
    let width: CGFloat

    /// A tick is drawn around its place, so the first and last stand one point inside.
    func x(_ dollars: Int) -> CGFloat {
        1 + (width - 2) * CGFloat(min(max(dollars, 0), stop)) / CGFloat(max(stop, 1))
    }

    /// One tick for every 25 dollars, or more when that would be too many to read at a glance.
    var ticks: [Int] {
        let steps = [25, 50, 100, 250, 500, 1000, 2500, 5000]
        let step = steps.first { stop / $0 <= 24 } ?? max(stop, 1)
        return Array(stride(from: 0, through: stop, by: step))
    }
}
