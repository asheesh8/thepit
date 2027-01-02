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
    /// What a counting number last said, so the next one can count from it.
    @ObservationIgnored var lastNumber: Int?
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
        let plan = MotionPlan(from: before, to: after, picked: flying)
        if !plan.picksFly { flying = nil }
        stage?.play(plan.steps, blank: (before.blank, after.blank), flies: plan.picksFly, lead: lead)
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
            let plan = MotionPlan(from: before, to: after, picked: nil)
            stage.play(plan.steps, blank: (before.blank, after.blank), flies: false, lead: 0)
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
