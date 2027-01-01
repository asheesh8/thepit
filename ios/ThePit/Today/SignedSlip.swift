import SwiftUI

/// What I signed this morning, kept in sight like a slip of paper. Tapping it opens every answer.
struct SignedSlip: View {
    let checkIn: CheckIn
    /// The first check-in on this iPhone is number 1.
    let number: Int
    /// I have just lost, so the promise is about the very next trade.
    var nextLossCounts = false
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Block {
                header
                Color.ink.frame(height: 2)
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(lines) { line in SlipLine(line: line) }
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                stub
            }
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
    }

    private var signedTime: String { (checkIn.signedAt ?? .now).formatted(date: .omitted, time: .shortened) }

    private var header: some View {
        HStack {
            Text("What I signed").font(.pitButton(17))
            Spacer(minLength: 12)
            Text(signedTime).font(.pitLabel(15)).foregroundStyle(Color.soft)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    /// The torn edge, with one bar for every question I answered.
    private var stub: some View {
        HStack {
            HStack(spacing: 4) {
                ForEach(checkIn.steps, id: \.self) { _ in Color.ink.frame(width: 10, height: 3) }
            }
            Spacer(minLength: 12)
            Text("Check-in no. \(number)").font(.pitLabel(14)).foregroundStyle(Color.soft).lineLimit(1)
        }
        .padding(.horizontal, 14).padding(.top, 9).padding(.bottom, 9)
        .overlay(alignment: .top) { TornEdge().frame(height: 14).offset(y: -7) }
    }

    private var lines: [SlipLine.Line] {
        var lines: [SlipLine.Line] = []
        if let stop = checkIn.stop { lines.append(.init(name: "Stop", value: stop.label)) }
        if let waitingFor = checkIn.waitingFor {
            lines.append(.init(name: "Wait for", value: waitingFor))
            // My own strategy says for itself when I get in.
            if checkIn.setup != .own { lines.append(.init(name: "Get in", value: "off the \(checkIn.entryMinutes)-minute")) }
        }
        if let promise = checkIn.promise {
            lines.append(.init(name: nextLossCounts ? "If I lose again" : "Two losses", value: promise.words))
        }
        return lines
    }

    private var spoken: String {
        let answers = lines.map { "\($0.name): \($0.value)." }.joined(separator: " ")
        return "Signed \(signedTime). \(answers) Check-in number \(number)."
    }
}

private struct SlipLine: View {
    struct Line: Identifiable {
        let name: String
        let value: String
        var id: String { name }
    }

    let line: Line
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 1) { name; value }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                name.frame(width: 96, alignment: .leading)
                value
            }
        }
    }

    private var name: some View { Text(line.name).font(.pitLabel(15)).foregroundStyle(Color.soft) }
    private var value: some View { Text(line.value).font(.pitButton(17)).multilineTextAlignment(.leading) }
}

/// A dotted line between two half circles, as where a ticket tears.
private struct TornEdge: View {
    var body: some View {
        HStack(spacing: 4) {
            notch(offset: -7)
            DottedLine().stroke(Color.soft, style: StrokeStyle(lineWidth: 1, dash: [2, 3])).frame(height: 1)
            notch(offset: 7)
        }
        .accessibilityHidden(true)
    }

    /// Half a circle in the color behind the slip, which covers the slip's own edge there.
    private func notch(offset: CGFloat) -> some View {
        Circle()
            .fill(Color.ground)
            .overlay { Circle().strokeBorder(Color.line, lineWidth: 1) }
            .frame(width: 14, height: 14)
            .offset(x: offset)
            .frame(width: 8, height: 14)
            .clipped()
    }
}

private struct DottedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
