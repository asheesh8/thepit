import SwiftUI
import UIKit

// MARK: Views

struct MotionLayer: UIViewRepresentable {
    let motion: Motion

    func makeUIView(context: Context) -> Stage {
        let stage = Stage()
        motion.stage = stage
        return stage
    }

    func updateUIView(_ stage: Stage, context: Context) { motion.stage = stage }
}

/// Plain paper. While the words move, it also shows the panel sliding to its new height.
struct Paper: View {
    @Environment(Motion.self) private var motion: Motion?

    var body: some View {
        ZStack {
            Color.paper
            if let motion { Sliding(motion: motion, moving: motion.moving) }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private struct Sliding: UIViewRepresentable {
        let motion: Motion
        let moving: Bool

        func makeUIView(context: Context) -> PaperView {
            let view = PaperView()
            motion.add(view)
            return view
        }

        func updateUIView(_ view: PaperView, context: Context) { view.panel.isHidden = !moving }
    }
}

final class PaperView: UIView {
    let panel = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        panel.backgroundColor = UIColor(Motion.panelColor)
        panel.layer.anchorPoint = .zero
        panel.layer.bounds = CGRect(x: 0, y: 0, width: 2000, height: 4000)
        addSubview(panel)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// The pages fill the screen, so a place on the page is a place on the screen.
    func stand(at edge: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        panel.layer.removeAllAnimations()
        panel.layer.position = CGPoint(x: 0, y: edge)
        CATransaction.commit()
    }

    func slide(from: CGFloat, to: CGFloat) {
        stand(at: from)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if from != to { panel.layer.go("position.y", from: from, to: to, for: Motion.Time.slide) }
        CATransaction.commit()
    }
}

/// The panel behind the answers. It says where it starts, and lets `Paper` show it while it moves.
struct PanelBack: ViewModifier {
    var moves = true
    @Environment(Motion.self) private var motion: Motion?

    func body(content: Content) -> some View {
        content
            .background(
                (moves && motion?.moving == true ? Color.clear : Motion.panelColor).ignoresSafeArea(edges: .bottom)
            )
            .onGeometryChange(for: CGFloat.self) {
                $0.frame(in: .global).minY
            } action: {
                if moves { motion?.panel = $0 }
            }
    }
}

/// The next question and its answers come together, with a short rise. The buttons work from the start.
struct Arrives: ViewModifier {
    enum Part { case question, answer, page, tray, bar }
    var part = Part.answer
    @Environment(Motion.self) private var motion: Motion?
    @State private var here = false

    func body(content: Content) -> some View {
        let here = here
        let rises = part == .answer
        let crossing = motion?.crossing == true
        // The line at the top stays while only the question changes.
        let animated = motion?.busy == true && (crossing || part != .bar)
        let delay = Motion.Time.wait + (crossing ? Motion.Time.lead : 0)
        content
            .animation(
                animated
                    ? .timingCurve(0.22, 0.75, 0.2, 1, duration: Motion.Time.come * Motion.pace).delay(
                        delay * Motion.pace
                    ) : nil
            ) { view in
                view
                    .offset(y: here || !rises ? 0 : 8)
                    // Something with no opacity at all can't be tapped, and the next answer must work at any moment.
                    .opacity(here ? 1 : 0.011)
            }
            .onAppear { self.here = true }
    }
}

/// Lets a button's words lift off when it is tapped.
struct Lifts: ViewModifier {
    let id: UUID
    let text: String
    var bare = true
    var behind = Motion.panelColor
    @Environment(Motion.self) private var motion: Motion?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .global)
            } action: {
                motion?.labels[id] = .init(text: text, frame: $0, bare: bare, behind: behind)
            }
            .onChange(of: text) { _, new in
                if let old = motion?.labels[id] {
                    motion?.labels[id] = .init(text: new, frame: old.frame, bare: bare, behind: behind)
                }
            }
            .onDisappear { motion?.labels[id] = nil }
    }
}

/// A button whose words fly into the page it opens.
struct Flying<Words: View>: View {
    let text: String
    var across = true
    var behind = Motion.panelColor
    let action: () -> Void
    @ViewBuilder var words: (Lifts) -> Words
    @Environment(Motion.self) private var motion: Motion?
    @State private var id = UUID()

    var body: some View {
        Button {
            motion?.lift(id, across: across)
            action()
        } label: {
            words(Lifts(id: id, text: text, behind: behind))
        }.buttonStyle(Pressed())
    }
}
