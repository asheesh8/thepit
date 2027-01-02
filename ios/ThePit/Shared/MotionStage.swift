import SwiftUI
import UIKit

// MARK: Moving pictures

extension CALayer {
    /// Moves something from here to there. The layer itself is already there, so nothing is left to clean up.
    func go(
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
    static let settle = CAMediaTimingFunction(controlPoints: 0.22, 0.75, 0.2, 1)
    static let even = CAMediaTimingFunction(name: .easeOut)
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

    func play(_ steps: [MotionPlan.Step], blank: (Motion.Blank?, Motion.Blank?), flies: Bool, lead: Double) {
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
                    let layers = make(step.to, from: step.from)
                    let time = step.way == .flies ? Time.flight : Time.slide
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
        case (let old?, let new?) where !flies || abs(old.y - new.y) <= 8:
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
        case (let old, let new):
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
