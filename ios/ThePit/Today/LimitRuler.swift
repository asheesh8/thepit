import SwiftUI

/// Today's stop drawn to scale: what is left, what is gone, and where I stand.
struct LimitRuler: View {
    /// The most I signed I would lose today.
    let stop: Int
    /// What I can still lose.
    let left: Int
    /// "lost 9:52 AM", over the part that is gone. Left out when there is no room for it.
    var lastLoss: String?

    var body: some View {
        Canvas { context, size in
            let scale = RulerScale(stop: stop, width: size.width)
            drawTicks(in: context, scale)
            drawLabels(in: context, scale)
            drawPointer(in: context, scale)
        }
        .frame(height: 66)
        .accessibilityElement()
        .accessibilityLabel("\(left.dollars) left of the \(stop.dollars) I can lose today")
    }

    private func drawTicks(in context: GraphicsContext, _ scale: RulerScale) {
        for (index, dollars) in scale.ticks.enumerated() {
            let length: CGFloat = index % 10 == 0 ? 17 : index % 5 == 0 ? 12 : 7
            var tick = Path()
            tick.move(to: CGPoint(x: scale.x(dollars), y: 30))
            tick.addLine(to: CGPoint(x: scale.x(dollars), y: 30 + length))
            let color = dollars > left ? Color.mark : .ink
            context.stroke(tick, with: .color(color), lineWidth: index % 10 == 0 ? 1.6 : 1)
        }
    }

    private func drawLabels(in context: GraphicsContext, _ scale: RulerScale) {
        for dollars in scale.labels {
            let label = Text(dollars == 0 ? "0" : dollars.dollars).font(.custom(PitFont.medium, fixedSize: 13)).foregroundStyle(Color.soft)
            let anchor: UnitPoint = dollars == 0 ? .topLeading : dollars == stop ? .topTrailing : .top
            let edge: CGFloat = dollars == 0 ? -4 : dollars == stop ? 4 : 0
            context.draw(label, at: CGPoint(x: scale.x(dollars) + edge, y: 50), anchor: anchor)
        }
    }

    private func drawPointer(in context: GraphicsContext, _ scale: RulerScale) {
        let now = scale.x(left)
        var arrow = Path()
        arrow.move(to: CGPoint(x: now - 6, y: 17))
        arrow.addLine(to: CGPoint(x: now + 6, y: 17))
        arrow.addLine(to: CGPoint(x: now, y: 26))
        arrow.closeSubpath()
        context.fill(arrow, with: .color(.ink))

        let word = Text("now").font(.custom(PitFont.bold, fixedSize: 13)).foregroundStyle(Color.ink)
        let wordX = min(max(now, 14), scale.width - 14)
        context.draw(word, at: CGPoint(x: wordX, y: 8))

        guard let lastLoss else { return }
        let loss = context.resolve(Text(lastLoss).font(.custom(PitFont.medium, fixedSize: 13)).foregroundStyle(Color.mark))
        let room = scale.x(stop) - wordX - 22
        guard loss.measure(in: CGSize(width: 300, height: 20)).width <= room else { return }
        context.draw(loss, at: CGPoint(x: wordX + 22, y: 8), anchor: .leading)
    }
}

/// Where each dollar amount stands on a ruler.
struct RulerScale {
    let stop: Int
    let width: CGFloat
    /// The tick at either end is drawn a little inside, so its label has room.
    private let margin: CGFloat = 4

    func x(_ dollars: Int) -> CGFloat {
        margin + (width - 2 * margin) * CGFloat(min(max(dollars, 0), stop)) / CGFloat(max(stop, 1))
    }

    /// One tick for every five dollars, or more when that would be too many to see.
    var ticks: [Int] {
        let steps = [5, 10, 25, 50, 100, 250, 500, 1000]
        let step = steps.first { stop / $0 <= 60 } ?? stop
        return Array(stride(from: 0, through: stop, by: max(step, 1)))
    }

    /// Zero, the stop, and a few round amounts between them that don't run into the stop's own label.
    var labels: [Int] {
        let steps = [25, 50, 100, 250, 500, 1000, 2500, 5000]
        let step = steps.first { stop / $0 <= 4 } ?? max(stop, 1)
        let between = stride(from: step, to: stop, by: step).filter { stop - $0 > stop / 6 }
        return [0] + between + [stop]
    }
}
