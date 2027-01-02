import SwiftUI

// MARK: Curves

private func part(_ time: Double, _ start: Double, _ length: Double) -> Double {
    min(1, max(0, (time - start) / length))
}

private func mix(_ a: CGFloat, _ b: CGFloat, _ p: Double) -> CGFloat { a + (b - a) * p }

private func settle(_ p: Double) -> Double { 1 - pow(1 - p, 4) }

/// A number that counts from what it was to what it is, when a page change brought it here.
struct Tally: View {
    let value: Int
    var largest: CGFloat
    /// Says whether a page change is moving things, and remembers the last number.
    let motion: Motion
    @Environment(\.pitWidth) private var width
    @State private var from: Int?
    @State private var start = Date.now

    var body: some View {
        Group {
            if let from {
                TimelineView(.animation) { clock in
                    let p = settle(part(clock.date.timeIntervalSince(start) / Motion.pace, 0.1, 0.45))
                    let now = Int((Double(from) + Double(value - from) * p).rounded())
                    Huge(text: now.dollars, largest: mix(size(from), size(value), p))
                }
            } else {
                Huge(text: value.dollars, largest: largest)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(value.dollars)
        .onAppear {
            if motion.moving, let last = motion.lastNumber, last != value {
                start = .now
                from = last
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 * Motion.pace) { from = nil }
            }
            motion.lastNumber = value
        }
        .onChange(of: value) { _, new in
            from = nil
            motion.lastNumber = new
        }
    }

    private func size(_ value: Int) -> CGFloat {
        min(
            largest,
            width / max(SentenceLayout.measure(String(value.dollars.map { $0.isNumber ? "0" : $0 }), bold: true), 0.1)
        )
    }
}
