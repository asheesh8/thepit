import SwiftUI
import UIKit

/// Sets the sentence as large as it will go in the space above the answers.
struct SentenceLayout {
    struct Word: Identifiable, Equatable {
        let id: Int
        let text: String
        let step: CheckIn.Step?
        let isBlank: Bool
        var x: CGFloat = 0
        var y: CGFloat = 0
        var width: CGFloat = 0
    }

    static let tracking: CGFloat = -0.025
    /// The font's own line box, as a share of its size.
    static let lineBox: CGFloat = 1.25
    static let smallest: CGFloat = 24

    let size: CGFloat
    let words: [Word]
    let height: CGFloat

    static func lineHeight(_ size: CGFloat) -> CGFloat { size * (size >= 76 ? 0.95 : size >= 50 ? 0.99 : 1.03) }

    /// A sentence that grows word by word only ever takes these sizes. Most answers then add words without
    /// moving the ones already there, instead of making everything a little smaller every time.
    static let steps: [CGFloat] = [124, 96, 76, 60, 50, 42, 36, 30, 24]

    /// With a `floor`, the sentence stays at least that large and may be taller than the space.
    init(
        _ phrases: [Phrase],
        in area: CGSize,
        largest: CGFloat,
        floor: CGFloat = SentenceLayout.smallest,
        steady: Bool = false
    ) {
        let largest = steady ? Self.steps.first { $0 <= largest } ?? Self.smallest : largest
        var size = largest
        var result = Self.place(phrases, width: area.width, size: size)
        while size > Self.smallest, result.tooWide || (size > floor && result.height > area.height) {
            size = steady ? Self.steps.first { $0 < size } ?? Self.smallest : size - 1
            result = Self.place(phrases, width: area.width, size: size)
        }
        self.size = size
        words = result.words
        height = result.height
    }

    private static func place(_ phrases: [Phrase], width: CGFloat, size: CGFloat) -> (
        words: [Word], height: CGFloat, tooWide: Bool
    ) {
        let space = measure(" ", bold: false) * size
        let line = lineHeight(size)
        var placed: [Word] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var tooWide = false
        func add(_ text: String, _ step: CheckIn.Step?, blank: Bool) {
            var wide = blank ? min(width * 0.93, max(size * 2.4, 130)) : measure(text, bold: step != nil) * size
            if blank, x > 0, x + wide > width, width - x >= max(size * 1.9, 100) { wide = width - x }
            if x > 0, x + wide > width {
                x = 0
                y += line
            }
            if wide > width { tooWide = true }
            placed.append(Word(id: placed.count, text: text, step: step, isBlank: blank, x: x, y: y, width: wide))
            x += wide + space
        }
        for phrase in phrases {
            if phrase.startsParagraph, !placed.isEmpty {
                x = 0
                y += line * 1.45
            }
            if phrase.isBlank {
                add("", nil, blank: true)
                continue
            }
            for word in phrase.text.split(separator: " ") { add(String(word), phrase.answers, blank: false) }
        }
        return (placed, placed.isEmpty ? 0 : y + line, tooWide)
    }

    private static var widths: [String: CGFloat] = [:]

    /// Width of a word at size 1. The font has no optical sizes, so widths scale evenly.
    static func measure(_ text: String, bold: Bool) -> CGFloat {
        let key = (bold ? "b" : "r") + text
        if let known = widths[key] { return known }
        let name = bold ? PitFont.bold : PitFont.regular
        let font = UIFont(name: name, size: 100) ?? .systemFont(ofSize: 100, weight: bold ? .bold : .regular)
        let width = (text as NSString).size(withAttributes: [.font: font, .kern: 100 * tracking]).width / 100
        widths[key] = width
        return width
    }
}

struct SentenceView: View {
    let phrases: [Phrase]
    let largest: CGFloat
    let ink: Color
    /// At the largest text sizes, keep the words large and scroll the earlier ones up out of the way.
    var scrolls = false
    /// This sentence is the page's own, so its words move when it changes.
    var moves = false
    /// One that is still being written, or is read right after.
    var steady = true
    var change: ((CheckIn.Step) -> Void)?

    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(Motion.self) private var motion: Motion?
    private struct Place: Equatable {
        let words: [SentenceLayout.Word]
        let size: CGFloat
        let origin: CGPoint
    }

    var body: some View {
        GeometryReader { area in
            let floor = scrolls && textSize.isAccessibilitySize ? min(36, largest) : SentenceLayout.smallest
            let layout = SentenceLayout(phrases, in: area.size, largest: largest, floor: floor, steady: steady)
            let over = layout.height > area.size.height
            let line = SentenceLayout.lineHeight(layout.size)
            let tail = layout.size * 0.1
            // Whole lines only, so no line is cut in half at the top.
            let shown =
                over && scrolls
                ? max(1, ((area.size.height - tail) / line).rounded(.down)) * line + tail * 0.3 : area.size.height
            ScrollView {
                ZStack(alignment: .topLeading) {
                    ForEach(layout.words) { word in
                        if word.isBlank { blank(word, layout.size) } else { text(word, layout.size) }
                    }
                }
                .frame(width: area.size.width, height: layout.height + (over ? tail : 0), alignment: .topLeading)
            }
            .defaultScrollAnchor(over && scrolls ? .bottom : .top)
            .scrollDisabled(!over)
            .id(over ? phrases.spoken : "")
            .frame(height: shown)
            .scrollIndicators(.hidden)
            // The tails of g, p and y reach a little below the last line.
            .scrollClipDisabled(!over)
            .onChange(
                of: Place(words: layout.words, size: layout.size, origin: area.frame(in: .global).origin),
                initial: true
            ) { _, place in
                if moves { motion?.arrive(over ? nil : scene(place)) }
            }
        }
        // While the words move, MotionLayer draws them. These stay for VoiceOver and for taps.
        .foregroundStyle(moves && motion?.moving == true ? .clear : ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(phrases.spoken)
        .accessibilityIdentifier("sentence")
        .accessibilityActions {
            if let change { ForEach(answered, id: \.self) { step in Button("Change \(step.name)") { change(step) } } }
        }
    }

    private var answered: [CheckIn.Step] {
        CheckIn.Step.allCases.filter { step in phrases.contains { $0.answers == step } }
    }

    private func scene(_ place: Place) -> Motion.Scene {
        let size = place.size
        var scene = Motion.Scene()
        let lines = Array(Set(place.words.map(\.y))).sorted()
        for word in place.words {
            if word.isBlank {
                scene.blank = .init(
                    x: place.origin.x + word.x,
                    y: place.origin.y + blankTop(word, size),
                    width: word.width
                )
            } else {
                scene.words.append(
                    .init(
                        text: word.text,
                        bold: word.step != nil,
                        x: place.origin.x + word.x,
                        y: place.origin.y + word.y + box(size),
                        width: word.width,
                        size: size,
                        line: lines.firstIndex(of: word.y) ?? 0
                    )
                )
            }
        }
        return scene
    }

    /// From the top of a line to the top of the font's own box.
    private func box(_ size: CGFloat) -> CGFloat {
        (SentenceLayout.lineHeight(size) - size * SentenceLayout.lineBox) / 2
    }

    private func blankTop(_ word: SentenceLayout.Word, _ size: CGFloat) -> CGFloat {
        // A blank alone on its line sits up close to the words it finishes.
        word.y + box(size) + size * 1.025 - 1 - (word.x == 0 && word.y > 0 ? size * 0.3 : 0)
    }

    private func text(_ word: SentenceLayout.Word, _ size: CGFloat) -> some View {
        Text(verbatim: word.text)
            .font(.custom(word.step == nil ? PitFont.regular : PitFont.bold, fixedSize: size))
            .tracking(size * SentenceLayout.tracking)
            .fixedSize()
            .contentShape(Rectangle())
            .onTapGesture { if let step = word.step { change?(step) } }
            .offset(x: word.x, y: word.y + box(size))
    }

    private func blank(_ word: SentenceLayout.Word, _ size: CGFloat) -> some View {
        (moves && motion?.moving == true ? Color.clear : .mark)
            .frame(width: word.width, height: 4)
            .offset(x: word.x, y: blankTop(word, size))
    }
}
