import SwiftUI
import UIKit

/// What happens between tapping an answer and the next question.
///
/// The tapped words lift off the red panel and fly into the sentence, turning from white to red as they cross
/// the panel's edge. The words already there move over, the app writes its next words, and the red settles at
/// its new height. The old question and its answers drop away first, then the new question comes, then its
/// answers, so it is clear what changed. The page itself never moves, and nothing waits: the next answer can
/// be tapped at any time.
///
/// Everything drawn is worked out from one clock, so a tap halfway through carries on from where the words are.
@Observable
final class Motion {
    struct Word: Equatable { var text: String; var bold: Bool; var x, y, width, size: CGFloat; var line = 0; var hidden = false }
    struct Blank: Equatable { var x, y, width: CGFloat }
    struct Scene: Equatable { var words: [Word] = []; var blank: Blank? }
    struct Label {
        let text: String
        let frame: CGRect
        /// The words stand on the red itself, so they leave a gap there. A white button stays white.
        let bare: Bool
    }

    /// Stretches every movement, so a film can be made in slow motion and played back smoothly.
    static var pace = 1.0
    private var length: Double { crossing ? 1.15 : 1.0 }
    /// When the picked words touch down.
    static let landing = 0.5

    private(set) var moving = false
    /// The whole page is changing. The old one clears first, so nothing ever flies over words that are still there.
    @ObservationIgnored private(set) var crossing = false
    /// How long the words wait for that.
    private var lead: Double { crossing ? 0.14 : 0 }
    /// The question standing in the panel. It goes before the answer passes it.
    @ObservationIgnored var question: CGRect?
    @ObservationIgnored private var asked: CGRect?
    @ObservationIgnored private var start = Date.distantPast
    @ObservationIgnored private var started = false
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var felt = 0
    @ObservationIgnored private var before = Scene()
    @ObservationIgnored private var after = Scene()
    @ObservationIgnored private var steps: [Step] = []
    @ObservationIgnored private var arrived = false
    @ObservationIgnored private var edgeBefore: CGFloat = 0
    /// Where the red panel starts on the page now showing.
    @ObservationIgnored var panel: CGFloat = -1
    @ObservationIgnored var labels: [UUID: Label] = [:]
    @ObservationIgnored private var lifted: Label?
    @ObservationIgnored private var liftsAcross = false
    @ObservationIgnored private var flying: Label?
    /// A picture of the page before. Within a sentence, only its red part is used.
    @ObservationIgnored private var old: (picture: Image, size: CGSize, whole: Bool)?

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

    /// With `across`, the words also fly when the next page is a different one.
    func lift(_ id: UUID, across: Bool = false) { lifted = labels[id]; liftsAcross = across }

    /// Call just before a page with other contents takes this one's place.
    func cross() {
        defer { lifted = nil }
        guard !UIAccessibility.isReduceMotionEnabled, panel >= 0 else { return stop() }
        edgeBefore = moving ? edge(at: .now) : panel
        old = picture(whole: true)
        crossing = true
        flying = liftsAcross ? lifted : nil
        before = Scene()
        after = Scene()
        steps = []
        begin()
        // The next page may have no sentence. If it has one, it says so.
        arrived = true
    }

    /// Call just before the sentence changes.
    func move() {
        defer { lifted = nil }
        guard !UIAccessibility.isReduceMotionEnabled, !(moving ? before : after).words.isEmpty || lifted != nil else { return }
        let now = Date.now
        (before, edgeBefore) = moving ? (scene(at: now), edge(at: now)) : (after, panel)
        flying = lifted
        old = picture(whole: false)
        crossing = false
        steps = before.words.map { Step(way: .stays, from: $0, to: $0) }
        after = before
        begin()
    }

    private func begin() {
        start = .now
        started = false
        asked = question
        question = nil
        arrived = false
        moving = true
        turn += 1
        let mine = turn
        // The next page has no sentence, so there is nothing to move to.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { if self.turn == mine, !self.arrived { self.moving = false } }
        // In case nothing is ever drawn.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2 + length * Self.pace) { if self.turn == mine { self.moving = false } }
    }

    /// The clock starts with the first picture drawn, so a phone that needs a moment shows the whole movement.
    private func tick(_ date: Date) {
        guard !started else { return }
        started = true
        start = date
        let mine = turn
        DispatchQueue.main.asyncAfter(deadline: .now() + length * Self.pace) { if self.turn == mine { self.moving = false } }
    }

    private func picture(whole: Bool) -> (Image, CGSize, Bool)? {
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        guard let window = windows.first else { return nil }
        let image = UIGraphicsImageRenderer(size: window.bounds.size).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) }
        return (Image(uiImage: image), window.bounds.size, whole)
    }

    /// The sentence as it will stand. Nothing means it has to scroll, and then it just appears.
    func arrive(_ scene: Scene?) {
        guard let scene else { moving = false; after = Scene(); return }
        after = scene
        arrived = true
        if moving {
            plan()
            let mine = turn
            if flying != nil, felt != turn {
                felt = turn
                DispatchQueue.main.asyncAfter(deadline: .now() + (Self.landing + lead) * Self.pace) {
                    if self.turn == mine { UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7) }
                }
            }
        }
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
        // "That’s it" and the like say nothing the sentence repeats, so they stay where they are.
        let new = after.words.enumerated().filter { kept[$0.offset] == nil }.map(\.element)
        let isNew = Set(new.map { Self.plain($0.text) })
        if !new.contains(where: { $0.bold && onButton.contains(Self.plain($0.text)) }), !onButton.isSubset(of: isNew) { flying = nil; button = [] }
        let flies = { (index: Int, word: Word) in
            self.flying != nil && kept[index] == nil && (word.bold || onButton.contains(Self.plain(word.text)))
        }
        let firstFlight = after.words.enumerated().first { flies($0.offset, $0.element) }?.offset
        var flights = 0, written = 0
        // One or two words can slide to another line. More would run over each other, so from the first of them on,
        // the sentence fades and comes back in its new lines. What stands before it stays in sight.
        let wrapped = kept.filter { $0.value.line != after.words[$0.key].line }.keys
        let breaks = wrapped.count < 3 ? Int.max : wrapped.min()!
        var along: CGFloat = 0

        steps = old.values.joined().filter { !$0.hidden }.map { Step(way: .leaves, from: $0, to: $0) }
        for (index, word) in after.words.enumerated() {
            if let from = kept[index] {
                if from.hidden { steps.append(Step(way: .written, from: word, to: word, delay: 0.1)) }
                else if index < breaks { steps.append(Step(way: .stays, from: from, to: word)) }
                else { steps.append(Step(way: .rewritten, from: from, to: word, delay: 0.14)) }
            } else if flies(index, word), let flying {
                let size = button.first?.size ?? Self.size(of: flying)
                var from = Word(text: word.text, bold: word.bold, x: flying.frame.minX + along, y: flying.frame.midY - size * SentenceLayout.lineBox / 2, width: 0, size: size)
                let match = button.firstIndex { Self.plain($0.text) == Self.plain(word.text) }
                if let match { from.x = button.remove(at: match).x }
                along += (SentenceLayout.measure(word.text, bold: word.bold) + SentenceLayout.measure(" ", bold: false)) * size
                steps.append(Step(way: .flies, from: from, to: word, delay: min(Double(flights) * 0.014, 0.07), appears: match == nil))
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
            return Drawn(word: step.to, opacity: ease(part(time, step.delay, 0.24)))
        case .stays:
            let p = settle(part(time, 0.02, 0.5))
            return Drawn(word: Word(text: step.to.text, bold: step.to.bold, x: mix(step.from.x, step.to.x, p), y: mix(step.from.y, step.to.y, p),
                                    width: step.to.width, size: mix(step.from.size, step.to.size, p)))
        case .flies:
            // The phrase crosses together with each word a moment behind the last, and drops onto the line.
            // Halfway it is a little larger, as if picked up off the page.
            let p = part(time, step.delay, 0.5), q = part(time, 0.04, 0.56)
            let size = mix(step.from.size, step.to.size, ease(q)) * (1 + 0.06 * sin(.pi * q))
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
        // Sliding to another line, it would strike through the words landing there. It closes, then opens again below them.
        case let (old?, new?) where flying != nil && abs(old.y - new.y) > 8:
            let out = ease(part(time, 0.1, 0.16)), come = ease(part(time, 0.5, 0.3))
            if out < 1 { return Blank(x: old.x + old.width * out, y: old.y, width: old.width * (1 - out)) }
            return Blank(x: new.x, y: new.y, width: new.width * come)
        case let (old?, new?): return Blank(x: mix(old.x, new.x, p), y: mix(old.y, new.y, p), width: mix(old.width, new.width, p))
        case let (nil, new?): return Blank(x: new.x, y: new.y, width: new.width * ease(part(time, 0.1, 0.34)))
        case let (old?, nil):
            let p = ease(part(time, 0, 0.16))
            return Blank(x: old.x + old.width * p, y: old.y, width: old.width * (1 - p))
        case (nil, nil): return nil
        }
    }

    private func scene(at date: Date) -> Scene {
        let now = time(date) - lead
        let words = steps.filter { $0.way != .leaves }.map { step in
            let item = drawn(step, now)
            var word = item.word
            word.line = step.to.line
            word.hidden = item.shown < 0.5 || (step.way == .rewritten && now >= step.delay && item.opacity < 0.5)
            return word
        }
        return Scene(words: words, blank: blank(now))
    }

    // MARK: Drawing

    func draw(in context: GraphicsContext, size: CGSize, origin: CGPoint, at date: Date) {
        tick(date)
        let now = time(date), edge = self.edge(at: date) - origin.y
        let words = steps.map { drawn($0, now - lead) }
        let line = blank(now - lead)
        // Red ink above the panel's edge, white ink below it.
        for above in [true, false] {
            var page = context
            page.clip(to: Path(above ? CGRect(x: 0, y: 0, width: size.width, height: max(0, edge)) : CGRect(x: 0, y: edge, width: size.width, height: max(0, size.height - edge))))
            let ink: Color = above ? .pit : .white
            // The old question and the answers that weren't picked drop away, leaving a gap where the picked one was.
            // When the whole page changes, its upper part fades too.
            let gone = part(now, 0, 0.16)
            if above, gone < 1, let old, old.whole {
                var paper = page
                paper.opacity = 1 - gone
                // Only its white part. Where it was red, the red slides away and uncovers the new page.
                paper.clip(to: Path(CGRect(x: 0, y: 0, width: size.width, height: max(0, edgeBefore - origin.y))))
                paper.draw(old.picture, in: CGRect(origin: CGPoint(x: -origin.x, y: -origin.y), size: old.size))
            }
            if !above, gone < 1, let old {
                var panel = page
                panel.opacity = 1 - gone
                let drop = 26 * gone * gone - origin.y
                // Only its red part, or the white above it would show when the red rises.
                panel.clip(to: Path(CGRect(x: 0, y: edgeBefore + drop, width: size.width, height: size.height)))
                panel.draw(old.picture, in: CGRect(origin: CGPoint(x: -origin.x, y: drop), size: old.size))
                if let asked { panel.fill(Path(asked.insetBy(dx: -3, dy: -2).offsetBy(dx: -origin.x, dy: drop)), with: .color(.pit.opacity(part(now, 0, 0.05)))) }
                if let flying, flying.bare { panel.fill(Path(flying.frame.insetBy(dx: -3, dy: -1).offsetBy(dx: -origin.x, dy: drop)), with: .color(.pit)) }
            }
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
    /// A page that is red from top to bottom.
    var red = false
    @Environment(Motion.self) private var motion: Motion?

    var body: some View {
        GeometryReader { page in
            let top = page.frame(in: .global).minY
            red && motion?.moving != true ? Color.pit : .white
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
        .onAppear { if red { motion?.panel = 0 } }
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
    enum Part { case question, answer, page, tray, bar }
    var part = Part.answer
    @Environment(Motion.self) private var motion: Motion?
    @State private var here = false

    func body(content: Content) -> some View {
        let here = here, part = part
        let crossing = motion?.crossing == true
        let own = switch part { case .question: 0.22; case .answer: 0.36; case .page, .bar: 0.06; case .tray: 0.18 }
        let delay = own + (crossing ? 0.12 : 0)
        // The line at the top stays while only the question changes.
        let animated = motion?.moving == true && (crossing || part != .bar)
        content
            .animation(animated ? .timingCurve(0.16, 1, 0.3, 1, duration: (part == .answer ? 0.55 : 0.4) * Motion.pace).delay(delay * Motion.pace) : nil) { view in
                view
                    .visualEffect { words, place in words.offset(x: here || part != .question ? 0 : -18, y: here || part != .answer ? 0 : 20 + max(0, place.frame(in: .global).minY - 380) * 0.16) }
                    // Something with no opacity at all can't be tapped, and the next answer must work at any moment.
                    .opacity(here ? 1 : 0.02)
            }
            .onAppear { self.here = true }
    }
}

/// Lets a button's words lift off when it is tapped.
struct Lifts: ViewModifier {
    let id: UUID
    let text: String
    var bare = true
    @Environment(Motion.self) private var motion: Motion?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { motion?.labels[id] = .init(text: text, frame: $0, bare: bare) }
            .onChange(of: text) { _, new in
                if let old = motion?.labels[id] { motion?.labels[id] = .init(text: new, frame: old.frame, bare: bare) }
            }
            .onDisappear { motion?.labels[id] = nil }
    }
}

/// A number that counts from what it was to what it is, when a page change brought it here.
struct Tally: View {
    let value: Int
    var largest: CGFloat
    @Environment(Pit.self) private var pit
    @Environment(\.pitWidth) private var width
    @State private var from: Int?
    @State private var start = Date.now

    var body: some View {
        Group {
            if let from {
                TimelineView(.animation) { clock in
                    let p = settle(part(clock.date.timeIntervalSince(start) / Motion.pace, 0.3, 0.8))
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
            if pit.motion.moving, let last = pit.shown, last != value {
                start = .now
                from = last
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.15 * Motion.pace) { from = nil }
            }
            pit.shown = value
        }
        .onChange(of: value) { _, new in from = nil; pit.shown = new }
    }

    private func size(_ value: Int) -> CGFloat {
        min(largest, width / max(SentenceLayout.measure(String(value.dollars.map { $0.isNumber ? "0" : $0 }), bold: true), 0.1))
    }
}

/// A button whose words fly into the page it opens.
struct Flying<Words: View>: View {
    let text: String
    var across = true
    let action: () -> Void
    @ViewBuilder var words: (Lifts) -> Words
    @Environment(Motion.self) private var motion: Motion?
    @State private var id = UUID()

    var body: some View {
        Button { motion?.lift(id, across: across); action() } label: { words(Lifts(id: id, text: text)) }.buttonStyle(Pressed())
    }
}
