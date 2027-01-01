import SwiftUI

/// The scale as a picture: the room left in ink, the room lost since the highest close in red.
struct ScaleView: View {
    let scale: AccountScale

    var body: some View {
        VStack(spacing: 6) {
            Canvas { context, size in draw(in: context, width: size.width) }.frame(height: 48)
            HStack {
                Text("fails \(scale.fails.balance)").foregroundStyle(Color.mark)
                Spacer(minLength: 8)
                if let passes = scale.passes { Text("passes \(passes.balance)").foregroundStyle(Color.soft) }
            }
            .font(.custom(PitFont.medium, size: 13, relativeTo: .caption))
            .lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(scale.spoken)
    }

    private func draw(in context: GraphicsContext, width: CGFloat) {
        func x(_ dollars: Int) -> CGFloat { 2 + (width - 4) * scale.place(dollars) }

        for dollars in scale.ticks {
            let length: CGFloat = dollars % (scale.step * 10) == 0 ? 13 : dollars % (scale.step * 5) == 0 ? 10 : 5
            let isLost = dollars > scale.now && dollars <= scale.highest ?? 0
            let color = isLost ? Color.mark : dollars <= scale.now ? .ink : .soft
            context.fill(Path(CGRect(x: x(dollars) - 0.5, y: 33, width: 1, height: length)), with: .color(color))
        }

        let now = x(scale.now)
        context.fill(Path(CGRect(x: x(scale.fails), y: 22, width: now - x(scale.fails), height: 8)), with: .color(.ink))
        if let highest = scale.highest {
            context.fill(Path(CGRect(x: now, y: 24.5, width: x(highest) - now, height: 3)), with: .color(.mark))
        }
        context.fill(Path(CGRect(x: x(scale.fails) - 1.5, y: 18, width: 3, height: 30)), with: .color(.mark))
        context.fill(Path(CGRect(x: now - 1, y: 15, width: 2, height: 33)), with: .color(.ink))
        if let passes = scale.passes {
            context.fill(Path(CGRect(x: x(passes) - 0.75, y: 18, width: 1.5, height: 30)), with: .color(.soft))
        }

        let word = Text("now").font(.custom(PitFont.bold, fixedSize: 13)).foregroundStyle(Color.ink)
        context.draw(word, at: CGPoint(x: min(max(now, 14), width - 14), y: 7))
    }
}
