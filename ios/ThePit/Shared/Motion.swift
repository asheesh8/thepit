import SwiftUI
import UIKit

/// What happens between tapping an answer and the next question.
///
/// The tapped words lift off the red panel and fly into the sentence, turning from white to red as they cross
/// the panel's edge. The words already there move over, the app writes its next words, and the red settles at
/// its new height. The page itself never moves, and nothing waits: the next answer can be tapped at any time.
///
/// Everything drawn is worked out from one clock, so a tap halfway through carries on from where the words are.
@Observable
final class Motion {
    struct Word: Equatable { var text: String; var bold: Bool; var x, y, width, size: CGFloat; var line = 0; var hidden = false }
    struct Blank: Equatable { var x, y, width: CGFloat }
    struct Scene: Equatable { var words: [Word] = []; var blank: Blank? }
    struct Label { let text: String; let frame: CGRect; let leaves: Bool }

    /// Stretches every movement, so a film can be made in slow motion and played back smoothly.
    static var pace = 1.0
    static let length = 0.92

    private(set) var moving = false
    @ObservationIgnored private var start = Date.distantPast
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var before = Scene()
    @ObservationIgnored private var after = Scene()
    @ObservationIgnored private var steps: [Step] = []
    @ObservationIgnored private var arrived = false
    @ObservationIgnored private var edgeBefore: CGFloat = 0
    /// Where the red panel starts on the page now showing.
    @ObservationIgnored var panel: CGFloat = 0
    @ObservationIgnored var labels: [UUID: Label] = [:]
    @ObservationIgnored private var lifted: Label?
    @ObservationIgnored private var flying: Label?
    @ObservationIgnored private var leaving: [Label] = []

    private struct Step {
        enum Way { case stays, flies, written, rewritten, leaves }
        let way: Way
        let from: Word
        let to: Word
        var delay = 0.0
        /// The word wasn't on the button, so it appears on the way.
        var appears = false
    }

    // MARK: Told by the pages

    func lift(_ id: UUID) { lifted = labels[id] }

    /// Call just before the sentence changes.
    func move() {
        defer { lifted = nil }
        guard !UIAccessibility.isReduceMotionEnabled, !(moving ? before : after).words.isEmpty || lifted != nil else { return }
        let now = Date.now
        (before, edgeBefore) = moving ? (scene(at: now), edge(at: now)) : (after, panel)
        flying = lifted
        leaving = labels.values.filter { $0.leaves && $0.frame != lifted?.frame }
        start = now
        arrived = false
        steps = before.words.map { Step(way: .stays, from: $0, to: $0) }
        after = before
        moving = true
        turn += 1
        let mine = turn
        // The next page has no sentence, so there is nothing to move to.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { if self.turn == mine, !self.arrived { self.moving = false } }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.length * Self.pace) { if self.turn == mine { self.moving = false } }
    }

    /// The sentence as it will stand. Nothing means it has to scroll, and then it just appears.
    func arrive(_ scene: Scene?) {
        guard let scene else { moving = false; after = Scene(); return }
        after = scene
        arrived = true
        if moving { plan() }
    }

    /// The trader went somewhere else.
    func stop() { moving = false; after = Scene(); turn += 1 }

    // MARK: Who goes where

    private func plan() {
        var old: [String: [Word]] = [:]
        for word in before.words { old["\(word.bold)\(word.text)", default: []].append(word) }
        var kept: [Int: Word] = [:]
        for (index, word) in after.words.enumerated() {
            let key = "\(word.bold)\(word.text)"
            if let first = old[key]?.first { kept[index] = first; old[key]!.removeFirst() }
        }

        var button = flying.map { Self.spread($0) } ?? []
        let onButton = Set(button.map { Self.plain($0.text) })
        let flies = { (index: Int, word: Word) in
            self.flying != nil && kept[index] == nil && (word.bold || onButton.contains(Self.plain(word.text)))
        }
        let firstFlight = after.words.enumerated().first { flies($0.offset, $0.element) }?.offset
        var flights = 0, written = 0
        var along: CGFloat = 0

        steps = old.values.joined().filter { !$0.hidden }.map { Step(way: .leaves, from: $0, to: $0) }
        for (index, word) in after.words.enumerated() {
            if let from = kept[index] {
                // A word that moves to another line is wiped and written there. Sliding across, it would run over the others.
                if from.hidden { steps.append(Step(way: .written, from: word, to: word, delay: 0.1)) }
                else { steps.append(Step(way: from.line == word.line ? .stays : .rewritten, from: from, to: word, delay: from.line == word.line ? 0 : 0.16)) }
            } else if flies(index, word), let flying {
                let size = button.first?.size ?? Self.size(of: flying)
                var from = Word(text: word.text, bold: word.bold, x: flying.frame.minX + along, y: flying.frame.midY - size * SentenceLayout.lineBox / 2, width: 0, size: size)
                let match = button.firstIndex { Self.plain($0.text) == Self.plain(word.text) }
                if let match { from.x = button.remove(at: match).x }
                along += (SentenceLayout.measure(word.text, bold: word.bold) + SentenceLayout.measure(" ", bold: false)) * size
                steps.append(Step(way: .flies, from: from, to: word, delay: min(Double(flights) * 0.035, 0.16), appears: match == nil))
                flights += 1
            } else {
                // Words before the answer set it up. Words after it wait until it has landed.
                let early = flying == nil || index < firstFlight ?? 0
                steps.append(Step(way: .written, from: word, to: word, delay: (early ? 0.1 : 0.42) + min(Double(written) * 0.05, early ? 0.2 : 0.22)))
                written += 1
            }
        }
    }

    private static func plain(_ text: String) -> String {
        text.lowercased().replacing("\u{A0}", with: "").trimmingCharacters(in: .punctuationCharacters)
    }

    private static func size(of label: Label) -> CGFloat { label.frame.width / max(SentenceLayout.measure(label.text, bold: true), 0.1) }

    /// The words on a button, each where it is on the page.
    private static func spread(_ label: Label) -> [Word] {
        let size = size(of: label)
        var x = label.frame.minX
        return label.text.split(separator: " ").map { part in
            let width = SentenceLayout.measure(String(part), bold: true) * size
            defer { x += width + SentenceLayout.measure(" ", bold: true) * size }
            return Word(text: String(part), bold: true, x: x, y: label.frame.midY - size * SentenceLayout.lineBox / 2, width: width, size: size)
        }
    }

    // MARK: The clock

    private func time(_ date: Date) -> Double { max(0, date.timeIntervalSince(start)) / Self.pace }

    func edge(at date: Date) -> CGFloat { mix(edgeBefore, panel, settle(part(time(date), 0.06, 0.5))) }

    private struct Drawn { var word: Word; var opacity = 1.0; var shown = 1.0 }

    private func drawn(_ step: Step, _ time: Double) -> Drawn {
        switch step.way {
        case .leaves: return Drawn(word: step.from, opacity: 1 - part(time, 0, 0.16))
        case .written: return Drawn(word: step.to, shown: ease(part(time, step.delay, 0.2)))
        case .rewritten:
            if time < step.delay { return Drawn(word: step.from, opacity: 1 - part(time, 0, 0.12)) }
            return Drawn(word: step.to, shown: ease(part(time, step.delay, 0.24)))
        case .stays:
            let p = settle(part(time, 0.02, 0.5))
            return Drawn(word: Word(text: step.to.text, bold: step.to.bold, x: mix(step.from.x, step.to.x, p), y: mix(step.from.y, step.to.y, p),
                                    width: step.to.width, size: mix(step.from.size, step.to.size, p)))
        case .flies:
            // The phrase crosses together while each word rises in turn, so it travels as a wave and drops onto the line.
            // Halfway it is a little larger, as if picked up off the page.
            let p = part(time, step.delay, 0.5), q = part(time, 0.04, 0.56)
            let size = mix(step.from.size, step.to.size, ease(q)) * (1 + 0.13 * sin(.pi * q))
            return Drawn(word: Word(text: step.to.text, bold: step.to.bold, x: mix(step.from.x, step.to.x, ease(q)), y: mix(step.from.y, step.to.y, land(p)),
                                    width: step.to.width, size: size),
                         opacity: step.appears ? part(p, 0, 0.35) : 1)
        }
    }

    private func blank(_ time: Double) -> Blank? {
        guard arrived else { return before.blank }
        // The line waits for the answer to land on it, then slides on to the next gap.
        let p = ease(part(time, flying == nil ? 0.05 : 0.26, 0.42))
        switch (before.blank, after.blank) {
        case let (old?, new?): return Blank(x: mix(old.x, new.x, p), y: mix(old.y, new.y, p), width: mix(old.width, new.width, p))
        case let (nil, new?): return Blank(x: new.x, y: new.y, width: new.width * p)
        case let (old?, nil):
            let p = ease(part(time, 0, 0.16))
            return Blank(x: old.x + old.width * p, y: old.y, width: old.width * (1 - p))
        case (nil, nil): return nil
        }
    }

    private func scene(at date: Date) -> Scene {
        let now = time(date)
        let words = steps.filter { $0.way != .leaves }.map { step in
            let item = drawn(step, now)
            var word = item.word
            word.line = step.to.line
            word.hidden = item.shown < 0.5
            return word
        }
        return Scene(words: words, blank: blank(now))
    }

    // MARK: Drawing

    func draw(in context: GraphicsContext, size: CGSize, origin: CGPoint, at date: Date) {
        let now = time(date), edge = self.edge(at: date) - origin.y
        let words = steps.map { drawn($0, now) }
        let line = blank(now)
        // Red ink above the panel's edge, white ink below it.
        for above in [true, false] {
            var page = context
            page.clip(to: Path(above ? CGRect(x: 0, y: 0, width: size.width, height: max(0, edge)) : CGRect(x: 0, y: edge, width: size.width, height: max(0, size.height - edge))))
            let ink: Color = above ? .pit : .white
            for item in words where item.opacity > 0 && item.shown > 0 {
                let word = item.word, top = word.y - origin.y, height = word.size * SentenceLayout.lineBox
                guard above ? top < edge : top + height > edge else { continue }
                var spot = page
                spot.opacity = item.opacity
                if item.shown < 1 { spot.clip(to: Path(CGRect(x: word.x - origin.x - 2, y: top, width: (word.width + 4) * item.shown, height: height))) }
                spot.draw(Text(verbatim: word.text).font(.custom(word.bold ? PitFont.bold : PitFont.regular, fixedSize: word.size))
                    .tracking(word.size * SentenceLayout.tracking).foregroundStyle(ink), at: CGPoint(x: word.x - origin.x, y: top), anchor: .topLeading)
            }
            if let line, line.width > 0.5 {
                page.fill(Path(CGRect(x: line.x - origin.x, y: line.y - origin.y, width: line.width, height: 4)), with: .color(ink))
            }
            // The answers that weren't picked drop away.
            let gone = part(now, 0, 0.17)
            if !above, gone < 1 {
                page.opacity = 1 - gone
                for label in leaving {
                    let size = Self.size(of: label)
                    page.draw(Text(verbatim: label.text).font(.pitBold(size)).tracking(size * SentenceLayout.tracking).foregroundStyle(ink),
                              at: CGPoint(x: label.frame.minX - origin.x, y: label.frame.midY - origin.y + 16 * gone * gone), anchor: .leading)
                }
            }
        }
    }
}

// MARK: Curves

private func part(_ time: Double, _ start: Double, _ length: Double) -> Double { min(1, max(0, (time - start) / length)) }
private func mix(_ a: CGFloat, _ b: CGFloat, _ p: Double) -> CGFloat { a + (b - a) * p }
private func ease(_ p: Double) -> Double { p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2 }
private func settle(_ p: Double) -> Double { 1 - pow(1 - p, 4) }
/// Goes a little past, then comes back to rest.
private func land(_ p: Double) -> Double { 1 + 1.9 * pow(p - 1, 3) + 0.9 * pow(p - 1, 2) }

// MARK: Views

/// Draws the words while they move, over every page.
struct MotionLayer: View {
    let motion: Motion

    var body: some View {
        if motion.moving {
            GeometryReader { page in
                let origin = page.frame(in: .global).origin
                TimelineView(.animation) { clock in
                    Canvas { context, size in motion.draw(in: context, size: size, origin: origin, at: clock.date) }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// White paper. While the words move, it also draws the red panel sliding to its new height.
struct Paper: View {
    @Environment(Motion.self) private var motion: Motion?

    var body: some View {
        GeometryReader { page in
            let top = page.frame(in: .global).minY
            Color.white
            if let motion, motion.moving {
                TimelineView(.animation) { clock in
                    Canvas { context, size in
                        let edge = motion.edge(at: clock.date) - top
                        context.fill(Path(CGRect(x: 0, y: edge, width: size.width, height: max(0, size.height - edge))), with: .color(.pit))
                    }
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// The red behind the answers. It says where it starts, and lets `Paper` draw it while it moves.
struct PanelBack: ViewModifier {
    var moves = true
    @Environment(Motion.self) private var motion: Motion?

    func body(content: Content) -> some View {
        content
            .background((moves && motion?.moving == true ? Color.clear : .pit).ignoresSafeArea(edges: .bottom))
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { if moves { motion?.panel = $0 } }
    }
}

/// New answers rise into place, the lower ones from a little further down. The button itself is there from the start.
struct Arrives: ViewModifier {
    @Environment(Motion.self) private var motion: Motion?
    @State private var here = false

    func body(content: Content) -> some View {
        let here = here
        content
            .animation(motion?.moving == true ? .timingCurve(0.16, 1, 0.3, 1, duration: 0.5 * Motion.pace).delay(0.13 * Motion.pace) : nil) { view in
                view
                    .visualEffect { words, place in words.offset(y: here ? 0 : 20 + max(0, place.frame(in: .global).minY - 380) * 0.12) }
                    .opacity(here ? 1 : 0)
            }
            .onAppear { self.here = true }
    }
}

/// Lets a button's words lift off when it is tapped.
struct Lifts: ViewModifier {
    let id: UUID
    let text: String
    var leaves = true
    @Environment(Motion.self) private var motion: Motion?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { motion?.labels[id] = .init(text: text, frame: $0, leaves: leaves) }
            .onChange(of: text) { _, new in
                if let old = motion?.labels[id] { motion?.labels[id] = .init(text: new, frame: old.frame, leaves: leaves) }
            }
            .onDisappear { motion?.labels[id] = nil }
    }
}
