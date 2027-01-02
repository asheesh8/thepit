import SwiftUI

/// The day as steps: across for waiting, down for a loss, up for a win. Red is only for a trade outside my plan,
/// and for my stop once I went past it.
struct StepsView: View {
    let steps: DaySteps

    private let height: CGFloat = 190
    /// Above this many, the amounts would stand on top of each other. They are in the rows below.
    private let mostAmounts = 5

    var body: some View {
        Canvas { context, size in draw(in: context, width: size.width) }
            .frame(height: height)
            .accessibilityElement()
            .accessibilityLabel(steps.spoken)
    }

    private func draw(in context: GraphicsContext, width: CGFloat) {
        drawEven(in: context, width: width)
        if let stop = steps.stop { drawStop(stop, in: context, width: width) }

        // Room at the right for the last amount.
        let stride = (width - 70) / CGFloat(max(1, steps.steps.count))
        for (index, step) in steps.steps.enumerated() {
            draw(step, from: CGFloat(index) * stride, stride: stride, in: context)
        }
    }

    /// Words need a line's height above the highest line, and the lowest line must not be cut.
    private func y(_ dollars: Int) -> CGFloat { 22 + (height - 28) * steps.place(dollars) }

    private func drawEven(in context: GraphicsContext, width: CGFloat) {
        context.fill(Path(CGRect(x: 0, y: y(0) - 0.5, width: width, height: 1)), with: .color(.line))
        let word = Text("even").font(.custom(PitFont.medium, fixedSize: 13)).foregroundStyle(Color.soft)
        context.draw(word, at: CGPoint(x: width, y: y(0) - 4), anchor: .bottomTrailing)
    }

    private func drawStop(_ stop: Int, in context: GraphicsContext, width: CGFloat) {
        var line = Path()
        line.move(to: CGPoint(x: 0, y: y(-stop)))
        line.addLine(to: CGPoint(x: width, y: y(-stop)))
        let color = steps.wentPastStop ? Color.mark : .ink
        context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.2, dash: [3, 4]))
        let word = Text("my stop, \(stop.dollars)")
            .font(.custom(PitFont.bold, fixedSize: 13)).foregroundStyle(color)
        context.draw(word, at: CGPoint(x: width, y: y(-stop) - 4), anchor: .bottomTrailing)
    }

    private func draw(_ step: DaySteps.Step, from start: CGFloat, stride: CGFloat, in context: GraphicsContext) {
        let middle = start + stride / 2
        let before = y(step.from)
        let after = y(step.to)
        let color = step.trade.inPlan ? Color.ink : .mark

        context.fill(Path(CGRect(x: start, y: before - 1, width: stride / 2, height: 2)), with: .color(.ink))
        context.fill(Path(CGRect(x: middle, y: after - 1, width: stride / 2, height: 2)), with: .color(.ink))
        let fall = CGRect(x: middle - 2.5, y: min(before, after) - 1, width: 5, height: abs(after - before) + 2)
        context.fill(Path(fall), with: .color(color))

        guard steps.steps.count <= mostAmounts else { return }
        let amount = Text(step.trade.result.signedDollars)
            .font(.custom(PitFont.bold, fixedSize: 15)).foregroundStyle(color)
        context.draw(amount, at: CGPoint(x: middle + 8, y: (before + after) / 2), anchor: .leading)
    }
}
