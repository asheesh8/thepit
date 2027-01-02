import SwiftUI
import UIKit

/// What happens between tapping an answer and the next question.
///
/// The tapped words lift off the panel and fly into the sentence, changing ink as they cross the panel's edge.
/// The words already there move over, the app's next words fade in, and the panel settles at its new height,
/// all at once and in about a third of a second. The page itself never moves, and nothing waits: the next
/// answer can be tapped at any time, and the words carry on from where they are.
///
/// Each word is a picture made once, and Core Animation moves it. Nothing is redrawn while it moves, so the
/// movement stays smooth however busy the app is.
@Observable
final class Motion {
    // MARK: Colors and times

    /// Words and the line above the panel's edge, then the same on the panel, then the panel itself.
    static let ink = Color.ink, panelInk = Color.panelInk
    static let mark = Color.mark, panelMark = Color.panelMark
    static let panelColor = Color.panel

    enum Time {
        /// The old question and answers go.
        static let out = 0.1
        /// The picked words cross.
        static let flight = 0.28
        /// The words already there, and the panel, move over.
        static let slide = 0.26
        /// The app's next words, the next question and its answers come.
        static let wait = 0.08, come = 0.2
        /// A whole page clears before anything flies over it.
        static let lead = 0.05
        static let all = 0.32
    }

    struct Word: Equatable {
        var text: String
        var bold: Bool
        var x, y, width, size: CGFloat
        var line = 0
        var opacity = 1.0
    }
    struct Blank: Equatable { var x, y, width: CGFloat }
    struct Scene: Equatable {
        var words: [Word] = []
        var blank: Blank?
    }
    struct Label {
        let text: String
        let frame: CGRect
        /// The words stand on the panel itself, so they leave a gap there. A filled button stays filled.
        let bare: Bool
        /// What the words stand on.
        var behind = Motion.panelColor
    }

    /// Stretches every movement, so it can be looked at in slow motion.
    static var pace = 1.0

    private(set) var moving = false { didSet { busy = moving } }
    /// The same, for views that only ask once and shouldn't be drawn again when it changes.
    @ObservationIgnored private(set) var busy = false
    /// The whole page is changing.
    @ObservationIgnored private(set) var crossing = false
    private var lead: Double { crossing ? Time.lead : 0 }
    /// The first picture of the new page is laid out, and everything is on its way.
    @ObservationIgnored private var launched = false
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var before = Scene()
    @ObservationIgnored private var after = Scene()
    @ObservationIgnored private var arrived = false
    @ObservationIgnored private(set) var edgeBefore: CGFloat = 0
    /// Where the panel starts on the page now showing.
    @ObservationIgnored var panel: CGFloat = -1 {
        didSet { if moving, launched, panel != oldValue { slideEdge(from: edgeNow) } }
    }
    @ObservationIgnored var labels: [UUID: Label] = [:]
    @ObservationIgnored private var lifted: Label?
    @ObservationIgnored private var liftsAcross = false
    @ObservationIgnored private var flying: Label?
    @ObservationIgnored weak var stage: Stage?
    @ObservationIgnored private let papers = NSHashTable<PaperView>.weakObjects()
    @ObservationIgnored private var starter: Starter?

    struct Step {
        enum Way { case stays, flies, written, rewritten, leaves }
        let way: Way
        let from: Word
        let to: Word
        /// How the button had it, when that isn't how the sentence does.
        var button: String?
    }

    // MARK: Told by the pages

    /// With `across`, the words also fly when the next page is a different one.
    func lift(_ id: UUID, across: Bool = false) {
        lifted = labels[id]
        liftsAcross = across
    }

    /// Call just before a page with other contents takes this one's place.
    func cross() {
        defer { lifted = nil }
        guard !UIAccessibility.isReduceMotionEnabled, panel >= 0, let stage else { return stop() }
        edgeBefore = edgeNow
        crossing = true
        flying = liftsAcross ? lifted : nil
        before = Scene()
        after = Scene()
        stage.hold(before, edge: edgeBefore, picked: flying, whole: true)
        begin()
    }

    /// Call just before the sentence changes.
    func move() {
        defer { lifted = nil }
        let now = moving ? (launched ? stage?.now() ?? after : before) : after
        guard !UIAccessibility.isReduceMotionEnabled, let stage, !now.words.isEmpty || lifted != nil else { return }
        edgeBefore = edgeNow
        before = now
        after = now
        crossing = false
        flying = lifted
        stage.hold(before, edge: edgeBefore, picked: flying, whole: false)
        begin()
    }

    private func begin() {
        arrived = false
        launched = false
        moving = true
        turn += 1
        for paper in papers.allObjects { paper.stand(at: edgeBefore) }
        let mine = turn
        // The next page is laid out between now and the next picture on the screen. Then everything starts together.
        starter = Starter { [weak self] pictures in
            guard let self, self.turn == mine, self.moving else { return true }
            // A page with no sentence, or the same one, never says it has arrived.
            guard self.arrived || pictures >= 2 else { return false }
            self.launch()
            return true
        }
    }

    private func launch() {
        launched = true
        stage?.goal = panel
        stage?.play(plan(), blank: (before.blank, after.blank), flies: flying != nil, lead: lead)
        slideEdge(from: edgeBefore)
        let mine = turn
        DispatchQueue.main.asyncAfter(deadline: .now() + (Time.all + lead) * Self.pace) {
            if self.turn == mine { self.finish() }
        }
        if flying != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + (Time.flight * 0.8 + lead) * Self.pace) {
                if self.turn == mine { UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7) }
            }
        }
    }

    private func finish() {
        moving = false
        launched = false
        starter = nil
        // The page's own words are back before these go, so there is never a moment with neither.
        let mine = turn
        starter = Starter { [weak self] pictures in
            guard let self, self.turn == mine else { return true }
            if pictures >= 2 {
                self.stage?.clear()
                return true
            }
            return false
        }
    }

    /// The sentence as it will stand. Nothing means it has to scroll, and then it just appears.
    func arrive(_ scene: Scene?) {
        guard let scene else {
            after = Scene()
            if moving { finish() }
            return
        }
        arrived = true
        guard scene != after || !launched else { return }
        if moving, launched, let stage {
            // The page moved while the words were on their way, so they go on to the new places.
            before = stage.now()
            after = scene
            flying = nil
            stage.goal = panel
            stage.play(plan(), blank: (before.blank, after.blank), flies: false, lead: 0)
        } else {
            after = scene
        }
    }

    /// The trader went somewhere else.
    func stop() {
        moving = false
        launched = false
        after = Scene()
        turn += 1
        starter = nil
        stage?.clear()
    }

    // MARK: The panel's edge

    private var edgeNow: CGFloat { moving ? (launched ? stage?.edge ?? panel : edgeBefore) : panel }

    private func slideEdge(from: CGFloat) {
        stage?.slideEdge(from: from, to: panel)
        for paper in papers.allObjects { paper.slide(from: from, to: panel) }
    }

    /// A page's paper is on the screen. Until everything starts, its panel stands where the last one did.
    func add(_ paper: PaperView) {
        papers.add(paper)
        if moving { paper.stand(at: launched ? panel : edgeBefore) }
    }

    // MARK: Who goes where

    private func plan() -> [Step] {
        var old: [String: [Word]] = [:]
        for word in before.words { old["\(word.bold)\(word.text)", default: []].append(word) }
        var kept: [Int: Word] = [:]
        for (index, word) in after.words.enumerated() {
            let key = "\(word.bold)\(word.text)"
            if let first = old[key]?.first {
                kept[index] = first
                old[key]!.removeFirst()
            }
        }

        var button = flying.map { Self.spread($0) } ?? []
        let onButton = Set(button.flatMap { Self.plain($0.text) })
        // "That’s it" and the like say nothing the sentence repeats, so they stay where they are.
        let new = after.words.enumerated().filter { kept[$0.offset] == nil }.map(\.element)
        let isNew = Set(new.flatMap { Self.plain($0.text) })
        if !new.contains(where: { $0.bold && !onButton.isDisjoint(with: Self.plain($0.text)) }),
            !onButton.isSubset(of: isNew)
        {
            flying = nil
            button = []
        }
        // Words sliding to another line would run through each other. So from the first of them on, the old lines
        // fade into the new ones. What stands before it stays in sight.
        let breaks = kept.filter { $0.value.line != after.words[$0.key].line }.keys.min() ?? Int.max
        var last: (index: Int, from: Word, to: Word)?

        var steps = old.values.joined().map { Step(way: .leaves, from: $0, to: $0) }
        for (index, word) in after.words.enumerated() {
            if let from = kept[index] {
                let same = from.x == word.x && from.y == word.y && from.size == word.size
                steps.append(Step(way: index < breaks || same ? .stays : .rewritten, from: from, to: word))
            } else if let picked = Self.take(word, from: &button) {
                var from = picked
                from.bold = word.bold
                // Words that land side by side cross side by side, even when the sentence leaves one out.
                if let last, last.index == index - 1, last.to.line == word.line {
                    from.x = last.from.x + (word.x - last.to.x) * from.size / word.size
                }
                last = (index, from, word)
                // The button may have it bolder, or with a capital. Then one fades into the other on the way.
                let differs = !word.bold || !word.text.hasPrefix(picked.text)
                steps.append(Step(way: .flies, from: from, to: word, button: differs ? picked.text : nil))
            } else {
                steps.append(Step(way: .written, from: word, to: word))
            }
        }
        return steps
    }

    /// The button's own word or words for this one. "5 to 6" is a single word in the sentence, so it never breaks.
    private static func take(_ word: Word, from button: inout [Word]) -> Word? {
        let parts = plain(word.text)
        guard !parts.isEmpty, button.count >= parts.count,
            let start = (0...(button.count - parts.count)).first(where: { start in
                parts.indices.allSatisfy { plain(button[start + $0].text) == [parts[$0]] }
            })
        else { return nil }
        let found = button[start..<(start + parts.count)]
        var first = found.first!
        first.text = found.map(\.text).joined(separator: "\u{A0}")
        first.width = found.last!.x + found.last!.width - first.x
        button.removeSubrange(start..<(start + parts.count))
        return first
    }

    private static func plain(_ text: String) -> [String] {
        text.lowercased().split { $0 == " " || $0 == "\u{A0}" }.map {
            $0.trimmingCharacters(in: .punctuationCharacters)
        }
    }

    private static func size(of label: Label) -> CGFloat {
        label.frame.width / max(SentenceLayout.measure(label.text, bold: true), 0.1)
    }

    /// The words on a button, each where it is on the page.
    private static func spread(_ label: Label) -> [Word] {
        let size = size(of: label)
        var x = label.frame.minX
        return label.text.split { $0 == " " || $0 == "\u{A0}" }.map { part in
            let width = SentenceLayout.measure(String(part), bold: true) * size
            defer { x += width + SentenceLayout.measure(" ", bold: true) * size }
            return Word(
                text: String(part),
                bold: true,
                x: x,
                y: label.frame.midY - size * SentenceLayout.lineBox / 2,
                width: width,
                size: size
            )
        }
    }
}

/// Counts the pictures the screen has shown, until it is told that's enough.
private final class Starter: NSObject {
    private var link: CADisplayLink?
    private var pictures = 0
    private let each: (Int) -> Bool

    init(_ each: @escaping (Int) -> Bool) {
        self.each = each
        super.init()
        link = CADisplayLink(target: Relay(self), selector: #selector(Relay.tick))
        link?.add(to: .main, forMode: .common)
    }

    deinit { link?.invalidate() }

    /// A display link holds on to its target, so it holds this instead.
    private final class Relay: NSObject {
        weak var owner: Starter?
        init(_ owner: Starter) { self.owner = owner }
        @objc func tick(_ link: CADisplayLink) {
            guard let owner else { return link.invalidate() }
            owner.pictures += 1
            if owner.each(owner.pictures) { link.invalidate() }
        }
    }
}

// MARK: Moving pictures

extension CALayer {
    /// Moves something from here to there. The layer itself is already there, so nothing is left to clean up.
    fileprivate func go(
        _ key: String,
        from: Any,
        to: Any,
        after delay: Double = 0,
        for length: Double,
        _ curve: CAMediaTimingFunction = .settle
    ) {
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = length * Motion.pace
        animation.beginTime = CACurrentMediaTime() + delay * Motion.pace
        animation.fillMode = .both
        animation.timingFunction = curve
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        setValue(to, forKeyPath: key)
        add(animation, forKey: key)
    }
}

extension CAMediaTimingFunction {
    /// Off at once, then gently to rest.
    fileprivate static let settle = CAMediaTimingFunction(controlPoints: 0.22, 0.75, 0.2, 1)
    fileprivate static let even = CAMediaTimingFunction(name: .easeOut)
}

/// One word, drawn once. Its place on the screen is the top left corner of its letters' box.
enum Ink {
    /// `spare` is room around the letters, so nothing that leans out of its box is cut off.
    static func draw(
        _ text: String,
        bold: Bool,
        size: CGFloat,
        color: CGColor,
        at fraction: CGPoint,
        spare: CGFloat,
        scale: CGFloat
    ) -> UIImage {
        let font =
            UIFont(name: bold ? PitFont.bold : PitFont.regular, size: size)
            ?? .systemFont(ofSize: size, weight: bold ? .bold : .regular)
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(
                string: text,
                attributes: [
                    .font: font, .kern: size * SentenceLayout.tracking,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                ]
            )
        )
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        let box = CGSize(
            width: (width + spare * 2).rounded(.up),
            height: (size * SentenceLayout.lineBox + spare * 2).rounded(.up)
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: box, format: format).image { picture in
            let page = picture.cgContext
            page.textMatrix = .identity
            page.translateBy(x: 0, y: box.height)
            page.scaleBy(x: 1, y: -1)
            page.textPosition = CGPoint(x: spare + fraction.x, y: box.height - spare - fraction.y - font.ascender)
            CTLineDraw(line, page)
        }
    }
}

/// Holds the words while they move, over every page.
final class Stage: UIView {
    /// What is above the panel's edge, and what is on the panel. Each shows only its own side of the edge.
    private let above = UIView(), below = UIView()
    private var items: [Item] = []
    private var lines: [[CALayer]] = []
    private weak var gap: UIView?
    /// Where the edge is going.
    var goal: CGFloat = .greatestFiniteMagnitude
    private var tall: CGFloat { max(bounds.height, 1) + 200 }

    private struct Item {
        let word: Motion.Word
        let layers: [CALayer]
        let leaves: Bool
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        drawn.countLimit = 200
        for side in [above, below] {
            side.layer.anchorPoint = .zero
            side.clipsToBounds = true
            addSubview(side)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Without animations nobody asked for.
    private func at(once work: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        traitCollection.performAsCurrent(work)
        CATransaction.commit()
    }

    // MARK: The edge

    private func stand(_ edge: CGFloat) {
        above.layer.removeAllAnimations()
        below.layer.removeAllAnimations()
        above.layer.position = .zero
        above.layer.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: max(0, edge))
        below.layer.position = CGPoint(x: 0, y: edge)
        below.layer.bounds = CGRect(x: 0, y: edge, width: bounds.width, height: tall)
    }

    /// Where the edge is at this moment.
    var edge: CGFloat { (below.layer.presentation() ?? below.layer).position.y }

    func slideEdge(from: CGFloat, to: CGFloat) {
        at {
            stand(from)
            guard from != to else { return }
            let time = Motion.Time.slide
            above.layer.go("bounds.size.height", from: max(0, from), to: max(0, to), for: time)
            below.layer.go("position.y", from: from, to: to, for: time)
            below.layer.go("bounds.origin.y", from: from, to: to, for: time)
        }
    }

    // MARK: Before

    /// Everything as it is now, standing still, while the next page is laid out underneath.
    func hold(_ scene: Motion.Scene, edge: CGFloat, picked: Motion.Label?, whole: Bool) {
        let window = window
        let size = bounds.size
        // A picture of the old page, or only of its panel. The screen already has it, so this takes no drawing.
        func picture(_ part: CGRect) -> UIView? {
            guard part.height > 1,
                let view = window?.resizableSnapshotView(from: part, afterScreenUpdates: false, withCapInsets: .zero)
            else { return nil }
            let frame = UIView(frame: part)
            view.frame = frame.bounds
            frame.addSubview(view)
            return frame
        }
        let panel = picture(CGRect(x: 0, y: max(0, edge), width: size.width, height: size.height - max(0, edge)))
        let page = whole ? picture(CGRect(x: 0, y: 0, width: size.width, height: min(size.height, max(0, edge)))) : nil
        at {
            clear()
            stand(edge)
            if let page { above.addSubview(page) }
            if let panel {
                if let picked, picked.bare {
                    // The picked words leave a gap as soon as they set off.
                    let gap = UIView(frame: picked.frame.insetBy(dx: -3, dy: -1).offsetBy(dx: 0, dy: -panel.frame.minY))
                    gap.backgroundColor = UIColor(picked.behind)
                    gap.isHidden = true
                    panel.addSubview(gap)
                    self.gap = gap
                }
                below.addSubview(panel)
            }
            put(scene)
        }
    }

    private func put(_ scene: Motion.Scene) {
        for word in scene.words where word.opacity > 0.01 {
            let layers = make(word, from: word)
            for layer in layers { layer.opacity = Float(word.opacity) }
            items.append(Item(word: word, layers: layers, leaves: false))
        }
        if let blank = scene.blank { lines = [rule(blank)] }
    }

    private func drop() {
        for item in items { item.layers.forEach { $0.removeFromSuperlayer() } }
        lines.joined().forEach { $0.removeFromSuperlayer() }
        items = []
        lines = []
    }

    func clear() {
        drop()
        for side in [above, below] { side.subviews.forEach { $0.removeFromSuperview() } }
    }

    // MARK: On the way

    func play(_ steps: [Motion.Step], blank: (Motion.Blank?, Motion.Blank?), flies: Bool, lead: Double) {
        typealias Time = Motion.Time
        at {
            drop()
            gap?.isHidden = !flies
            for side in [above, below] {
                for picture in side.subviews where picture.layer.opacity == 1 {
                    picture.layer.go("opacity", from: 1, to: 0, for: Time.out, .even)
                }
            }
            for step in steps {
                switch step.way {
                case .leaves: fade(step.from, out: true)
                case .rewritten:
                    fade(step.from, out: true)
                    fade(step.to, from: 0, after: lead + 0.06, for: 0.16)
                case .written:
                    // Not before the picked words have passed.
                    let wait = flies ? 0.16 : Time.wait
                    fade(step.to, from: 0, after: lead + wait, for: Time.all - wait)
                case .stays, .flies:
                    let layers = make(step.to, from: step.from), time = step.way == .flies ? Time.flight : Time.slide
                    let scale = step.from.size / step.to.size
                    for layer in layers {
                        let there = layer.position
                        layer.go(
                            "position",
                            from: CGPoint(x: there.x + step.from.x - step.to.x, y: there.y + step.from.y - step.to.y),
                            to: there,
                            after: lead,
                            for: time
                        )
                        if scale != 1 { layer.go("transform.scale", from: scale, to: 1, after: lead, for: time) }
                        if step.button != nil {
                            layer.go("opacity", from: 0, to: 1, after: lead, for: 0.14, .even)
                        } else if step.from.opacity < 1 {
                            layer.go("opacity", from: step.from.opacity, to: 1, for: 0.12, .even)
                        }
                    }
                    items.append(Item(word: step.to, layers: layers, leaves: false))
                    if let text = step.button {
                        var word = step.to
                        (word.text, word.bold) = (text, true)
                        let before = make(word, from: step.from)
                        for (layer, other) in zip(before, layers) {
                            for key in ["position", "transform.scale"] {
                                if let animation = other.animation(forKey: key) { layer.add(animation, forKey: key) }
                            }
                            layer.go("opacity", from: 1, to: 0, after: lead, for: 0.14, .even)
                        }
                        items.append(Item(word: word, layers: before, leaves: true))
                    }
                }
            }
            play(blank, flies: flies, lead: lead)
        }
    }

    private func fade(_ word: Motion.Word, out: Bool) {
        let layers = make(word, from: word)
        for layer in layers { layer.go("opacity", from: word.opacity, to: 0, for: Motion.Time.out, .even) }
        items.append(Item(word: word, layers: layers, leaves: true))
    }

    private func fade(_ word: Motion.Word, from: Double, after delay: Double, for length: Double) {
        let layers = make(word, from: word)
        for layer in layers { layer.go("opacity", from: from, to: 1, after: delay, for: length, .even) }
        items.append(Item(word: word, layers: layers, leaves: false))
    }

    /// The line to write on slides to the next gap. To another line it closes here and opens there,
    /// or it would strike through the words on its way.
    private func play(_ blank: (Motion.Blank?, Motion.Blank?), flies: Bool, lead: Double) {
        typealias Time = Motion.Time
        switch blank {
        case let (old?, new?) where !flies || abs(old.y - new.y) <= 8:
            let line = rule(new)
            for layer in line {
                layer.go(
                    "position",
                    from: CGPoint(x: old.x, y: old.y),
                    to: layer.position,
                    after: lead,
                    for: Time.slide
                )
                layer.go("bounds.size.width", from: old.width, to: new.width, after: lead, for: Time.slide)
            }
            lines = [line]
        case let (old, new):
            if let old {
                let line = rule(old)
                for layer in line { layer.go("opacity", from: 1, to: 0, for: Time.out, .even) }
                lines.append(line)
            }
            if let new {
                let line = rule(new)
                for layer in line {
                    layer.go("bounds.size.width", from: 0, to: new.width, after: lead + Time.wait, for: 0.24)
                }
                lines.append(line)
            }
        }
    }

    /// Everything as it is at this moment, for a tap halfway through.
    func now() -> Motion.Scene {
        var scene = Motion.Scene()
        for item in items where !item.leaves {
            guard let layer = item.layers.first else { continue }
            let shown = layer.presentation() ?? layer
            var word = item.word
            let scale = shown.value(forKeyPath: "transform.scale.x") as? CGFloat ?? 1
            word.x += shown.position.x - layer.position.x
            word.y += shown.position.y - layer.position.y
            word.size *= scale
            word.width *= scale
            word.opacity = Double(shown.opacity)
            scene.words.append(word)
        }
        if let layer = lines.last?.first {
            let shown = layer.presentation() ?? layer
            scene.blank = .init(x: shown.position.x, y: shown.position.y, width: shown.bounds.width)
        }
        return scene
    }

    // MARK: Pictures

    /// A word that stays looks the same after the next answer, so it isn't drawn again.
    private let drawn = NSCache<NSString, UIImage>()

    private func picture(_ word: Motion.Word, color: CGColor, at fraction: CGPoint, spare: CGFloat) -> UIImage {
        let key =
            "\(word.text)|\(word.bold)|\(word.size)|\(Int((fraction.x * 100).rounded())),\(Int((fraction.y * 100).rounded()))|\(color.components ?? [])"
            as NSString
        if let known = drawn.object(forKey: key) { return known }
        let image = Ink.draw(
            word.text,
            bold: word.bold,
            size: word.size,
            color: color,
            at: fraction,
            spare: spare,
            scale: pixels
        )
        drawn.setObject(image, forKey: key)
        return image
    }

    private var pixels: CGFloat { max(1, traitCollection.displayScale) }

    /// A word where it will stand, in the page's ink and in the panel's.
    private func make(_ word: Motion.Word, from: Motion.Word) -> [CALayer] {
        let spare = (word.size * 0.3).rounded(.up)
        // Whole pixels for the picture, and what is left over goes into the drawing, so it stands exactly where the
        // page's own word does.
        let corner = CGPoint(x: (word.x * pixels).rounded(.down) / pixels, y: (word.y * pixels).rounded(.down) / pixels)
        // Only the words that touch the panel need the second one.
        let lowest = max(word.y + word.size * SentenceLayout.lineBox, from.y + from.size * SentenceLayout.lineBox)
        let onPanel = lowest > min(edge, below.layer.position.y, goal) - 4
        return (onPanel ? [(above, Motion.ink), (below, Motion.panelInk)] : [(above, Motion.ink)]).map { side, color in
            let image = picture(
                word,
                color: UIColor(color).resolvedColor(with: traitCollection).cgColor,
                at: CGPoint(x: word.x - corner.x, y: word.y - corner.y),
                spare: spare
            )
            let layer = CALayer()
            layer.contents = image.cgImage
            layer.contentsScale = pixels
            layer.bounds = CGRect(origin: .zero, size: image.size)
            layer.anchorPoint = CGPoint(x: spare / image.size.width, y: spare / image.size.height)
            layer.position = corner
            side.layer.addSublayer(layer)
            return layer
        }
    }

    private func rule(_ blank: Motion.Blank) -> [CALayer] {
        [(above, Motion.mark), (below, Motion.panelMark)].map { side, color in
            let layer = CALayer()
            layer.backgroundColor = UIColor(color).resolvedColor(with: traitCollection).cgColor
            layer.anchorPoint = .zero
            layer.bounds = CGRect(x: 0, y: 0, width: blank.width, height: 4)
            layer.position = CGPoint(x: blank.x, y: blank.y)
            side.layer.addSublayer(layer)
            return layer
        }
    }
}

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
        let here = here, rises = part == .answer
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

// MARK: Curves

private func part(_ time: Double, _ start: Double, _ length: Double) -> Double {
    min(1, max(0, (time - start) / length))
}
private func mix(_ a: CGFloat, _ b: CGFloat, _ p: Double) -> CGFloat { a + (b - a) * p }
private func settle(_ p: Double) -> Double { 1 - pow(1 - p, 4) }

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
            if pit.motion.moving, let last = pit.shown, last != value {
                start = .now
                from = last
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 * Motion.pace) { from = nil }
            }
            pit.shown = value
        }
        .onChange(of: value) { _, new in
            from = nil
            pit.shown = new
        }
    }

    private func size(_ value: Int) -> CGFloat {
        min(
            largest,
            width / max(SentenceLayout.measure(String(value.dollars.map { $0.isNumber ? "0" : $0 }), bold: true), 0.1)
        )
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
