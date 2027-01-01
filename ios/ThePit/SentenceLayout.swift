import SwiftUI
import UIKit

enum PitFont {
    static let regular = "FamiljenGrotesk-Regular"
    static let medium = "FamiljenGrotesk-Medium"
    static let bold = "FamiljenGrotesk-Bold"
}

extension Font {
    /// Small labels grow with the reader's text size setting.
    static func pitLabel(_ size: CGFloat) -> Font { .custom(PitFont.medium, size: size, relativeTo: .subheadline) }
    static func pitBold(_ size: CGFloat) -> Font { .custom(PitFont.bold, fixedSize: size) }
}

extension Color {
    static let pit = Color(red: 201 / 255, green: 42 / 255, blue: 55 / 255)
}

/// Sets the sentence as large as it will go in the space above the answers.
struct SentenceLayout {
    struct Word: Identifiable {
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

    init(_ phrases: [Phrase], in area: CGSize, largest: CGFloat) {
        var size = largest
        var result = Self.place(phrases, width: area.width, size: size)
        while size > Self.smallest, result.height > area.height || result.tooWide {
            size -= 1
            result = Self.place(phrases, width: area.width, size: size)
        }
        self.size = size
        words = result.words
        height = result.height
    }

    private static func place(_ phrases: [Phrase], width: CGFloat, size: CGFloat) -> (words: [Word], height: CGFloat, tooWide: Bool) {
        let space = measure(" ", bold: false) * size
        let line = lineHeight(size)
        var placed: [Word] = []
        var x: CGFloat = 0, y: CGFloat = 0, tooWide = false
        func add(_ text: String, _ step: CheckIn.Step?, blank: Bool) {
            var wide = blank ? min(width * 0.93, max(size * 2.4, 130)) : measure(text, bold: step != nil) * size
            if blank, x > 0, x + wide > width, width - x >= max(size * 1.9, 100) { wide = width - x }
            if x > 0, x + wide > width { x = 0; y += line }
            if wide > width { tooWide = true }
            placed.append(Word(id: placed.count, text: text, step: step, isBlank: blank, x: x, y: y, width: wide))
            x += wide + space
        }
        for phrase in phrases {
            if phrase.isBlank { add("", nil, blank: true); continue }
            for word in phrase.text.split(separator: " ") { add(String(word), phrase.answers, blank: false) }
        }
        return (placed, placed.isEmpty ? 0 : y + line, tooWide)
    }

    private static var widths: [String: CGFloat] = [:]

    /// Width of a word at size 1. The font has no optical sizes, so widths scale evenly.
    private static func measure(_ text: String, bold: Bool) -> CGFloat {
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
    var change: ((CheckIn.Step) -> Void)?

    var body: some View {
        GeometryReader { area in
            let layout = SentenceLayout(phrases, in: area.size, largest: largest)
            ScrollView {
                ZStack(alignment: .topLeading) {
                    ForEach(layout.words) { word in
                        if word.isBlank { blank(word, layout.size) } else { text(word, layout.size) }
                    }
                }
                .frame(width: area.size.width, height: layout.height, alignment: .topLeading)
            }
            .scrollDisabled(layout.height <= area.size.height)
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(phrases.map { $0.isBlank ? "blank" : $0.text }.joined(separator: " "))
        .accessibilityIdentifier("sentence")
    }

    private func text(_ word: SentenceLayout.Word, _ size: CGFloat) -> some View {
        Text(verbatim: word.text)
            .font(.custom(word.step == nil ? PitFont.regular : PitFont.bold, fixedSize: size))
            .tracking(size * SentenceLayout.tracking)
            .fixedSize()
            .contentShape(Rectangle())
            .onTapGesture { if let step = word.step { change?(step) } }
            .offset(x: word.x, y: word.y + (SentenceLayout.lineHeight(size) - size * SentenceLayout.lineBox) / 2)
    }

    private func blank(_ word: SentenceLayout.Word, _ size: CGFloat) -> some View {
        let box = (SentenceLayout.lineHeight(size) - size * SentenceLayout.lineBox) / 2
        return Rectangle()
            .frame(width: word.width, height: 4)
            .offset(x: word.x, y: word.y + box + size * 1.025 - 1)
    }
}
