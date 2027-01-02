import XCTest

@testable import ThePit

/// Which words stay, fly, fade or go when the sentence changes. Nothing is drawn here.
final class MotionPlanTests: XCTestCase {
    private func word(_ text: String, x: CGFloat, line: Int = 0, bold: Bool = false) -> Motion.Word {
        Motion.Word(text: text, bold: bold, x: x, y: CGFloat(line) * 50, width: 40, size: 50, line: line)
    }

    private func button(_ text: String) -> Motion.Label {
        Motion.Label(text: text, frame: CGRect(x: 20, y: 600, width: 200, height: 60), bare: true)
    }

    private func ways(_ plan: MotionPlan) -> [String: MotionPlan.Step.Way] {
        Dictionary(plan.steps.map { ($0.to.text, $0.way) }) { first, _ in first }
    }

    func testThePickedWordsFlyAndTheRestStaysOrArrives() throws {
        let before = Motion.Scene(words: [word("I’m", x: 0)])
        let after = Motion.Scene(words: [word("I’m", x: 0), word("calm.", x: 50, bold: true), word("Now", x: 120)])
        let plan = MotionPlan(from: before, to: after, picked: button("Calm"))

        XCTAssertTrue(plan.picksFly)
        XCTAssertEqual(ways(plan), ["I’m": .stays, "calm.": .flies, "Now": .written])
        // The button has a capital and the sentence doesn't, so one fades into the other.
        XCTAssertEqual(plan.steps.first { $0.way == .flies }?.button, "Calm")
    }

    func testAButtonTheSentenceDoesNotRepeatStaysWhereItIs() {
        let scene = Motion.Scene(words: [word("I’m", x: 0)])
        let after = Motion.Scene(words: [word("I’m", x: 0), word("tired.", x: 50, bold: true)])
        let plan = MotionPlan(from: scene, to: after, picked: button("That’s it"))

        XCTAssertFalse(plan.picksFly)
        XCTAssertEqual(ways(plan), ["I’m": .stays, "tired.": .written])
    }

    func testWordsFromTheFirstNewLineOnFadeInsteadOfCrossing() {
        let before = Motion.Scene(words: [word("I", x: 0), word("slept", x: 20), word("well", x: 80)])
        let after = Motion.Scene(words: [word("I", x: 5), word("slept", x: 0, line: 1), word("well", x: 60, line: 1)])
        let plan = MotionPlan(from: before, to: after, picked: nil)

        XCTAssertEqual(ways(plan), ["I": .stays, "slept": .rewritten, "well": .rewritten])
    }

    func testWordsThatAreGoneLeave() {
        let before = Motion.Scene(words: [word("I", x: 0), word("lost", x: 20)])
        let plan = MotionPlan(from: before, to: Motion.Scene(words: [word("I", x: 0)]), picked: nil)

        XCTAssertEqual(ways(plan), ["I": .stays, "lost": .leaves])
    }
}
