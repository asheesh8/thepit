import CoreGraphics
import Foundation

/// Decides what every word does when one sentence becomes the next. `Motion` says when, and `Stage` draws it.
struct MotionPlan {
    struct Step {
        enum Way { case stays, flies, written, rewritten, leaves }
        let way: Way
        let from: Motion.Word
        let to: Motion.Word
        /// How the button had it, when that isn't how the sentence does.
        var button: String?
    }

    let steps: [Step]
    /// The words on the tapped button are in the new sentence, so they fly there.
    let picksFly: Bool

    init(from before: Motion.Scene, to after: Motion.Scene, picked: Motion.Label?) {
        let match = Self.match(before.words, with: after.words)
        let newWords = after.words.enumerated().filter { match.kept[$0.offset] == nil }.map(\.element)
        let onButton = picked.map { Self.spread($0) } ?? []
        picksFly = picked != nil && Self.isAnswer(onButton, in: newWords)

        var button = picksFly ? onButton : []
        let firstMovedLine = Self.firstWordOnAnotherLine(match.kept, in: after.words)
        var lastFlown: (index: Int, from: Motion.Word, to: Motion.Word)?
        var steps = match.gone.map { Step(way: .leaves, from: $0, to: $0) }
        for (index, word) in after.words.enumerated() {
            if let from = match.kept[index] {
                let stands = from.x == word.x && from.y == word.y && from.size == word.size
                steps.append(Step(way: index < firstMovedLine || stands ? .stays : .rewritten, from: from, to: word))
            } else if let picked = Self.takeWords(like: word, from: &button) {
                var from = picked
                from.bold = word.bold
                // Words that land side by side cross side by side, even when the sentence leaves one out.
                if let last = lastFlown, last.index == index - 1, last.to.line == word.line {
                    from.x = last.from.x + (word.x - last.to.x) * from.size / word.size
                }
                lastFlown = (index, from, word)
                // The button may have it bolder, or with a capital. Then one fades into the other on the way.
                let differs = !word.bold || !word.text.hasPrefix(picked.text)
                steps.append(Step(way: .flies, from: from, to: word, button: differs ? picked.text : nil))
            } else {
                steps.append(Step(way: .written, from: word, to: word))
            }
        }
        self.steps = steps
    }

    /// Which words are in both sentences. `kept` holds the old word by its place in the new sentence.
    private static func match(
        _ old: [Motion.Word],
        with new: [Motion.Word]
    ) -> (kept: [Int: Motion.Word], gone: [Motion.Word]) {
        var left = Dictionary(grouping: old) { "\($0.bold)\($0.text)" }
        var kept: [Int: Motion.Word] = [:]
        for (index, word) in new.enumerated() {
            let key = "\(word.bold)\(word.text)"
            guard let first = left[key]?.first else { continue }
            kept[index] = first
            left[key]?.removeFirst()
        }
        return (kept, left.values.flatMap { $0 })
    }

    /// "That’s it" and the like say nothing the sentence repeats, so they stay where they are.
    private static func isAnswer(_ button: [Motion.Word], in newWords: [Motion.Word]) -> Bool {
        let onButton = Set(button.flatMap { bareWords($0.text) })
        let isNew = Set(newWords.flatMap { bareWords($0.text) })
        let namesTheAnswer = newWords.contains { $0.bold && !onButton.isDisjoint(with: bareWords($0.text)) }
        return namesTheAnswer || onButton.isSubset(of: isNew)
    }

    /// Words sliding to another line would run through each other. So from the first of them on, the old lines
    /// fade into the new ones. What stands before it stays in sight.
    private static func firstWordOnAnotherLine(_ kept: [Int: Motion.Word], in words: [Motion.Word]) -> Int {
        kept.filter { index, old in old.line != words[index].line }.keys.min() ?? Int.max
    }

    /// The button's own word or words for this one. "5 to 6" is a single word in the sentence, so it never breaks.
    private static func takeWords(like word: Motion.Word, from button: inout [Motion.Word]) -> Motion.Word? {
        let parts = bareWords(word.text)
        guard !parts.isEmpty, button.count >= parts.count,
            let start = (0...(button.count - parts.count)).first(where: { start in
                parts.indices.allSatisfy { bareWords(button[start + $0].text) == [parts[$0]] }
            })
        else { return nil }
        let found = button[start..<(start + parts.count)]
        var first = found.first!
        first.text = found.map(\.text).joined(separator: "\u{A0}")
        first.width = found.last!.x + found.last!.width - first.x
        button.removeSubrange(start..<(start + parts.count))
        return first
    }

    /// Without capitals and punctuation, so a button and the sentence can be compared.
    private static func bareWords(_ text: String) -> [String] {
        text.lowercased().split { $0 == " " || $0 == "\u{A0}" }.map {
            $0.trimmingCharacters(in: .punctuationCharacters)
        }
    }

    private static func size(of label: Motion.Label) -> CGFloat {
        label.frame.width / max(SentenceLayout.measure(label.text, bold: true), 0.1)
    }

    /// The words on a button, each where it is on the page.
    private static func spread(_ label: Motion.Label) -> [Motion.Word] {
        let size = size(of: label)
        var x = label.frame.minX
        return label.text.split { $0 == " " || $0 == "\u{A0}" }.map { part in
            let width = SentenceLayout.measure(String(part), bold: true) * size
            defer { x += width + SentenceLayout.measure(" ", bold: true) * size }
            return Motion.Word(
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
