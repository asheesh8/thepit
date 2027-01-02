import SwiftUI

/// A strategy as one page to save, send or print. Mostly white, so it prints without soaking the paper.
struct StrategyPicture: View {
    let strategy: Strategy
    private let width: CGFloat = 360

    var body: some View {
        let inside = width - 52
        let name = SentenceLayout([.mine(strategy.name)], in: CGSize(width: inside, height: 190), largest: 76)
        VStack(alignment: .leading, spacing: 0) {
            // The app's own sentence fades in, and a picture is taken before it has.
            Words([.mine(strategy.name)], size: name.size).padding(.bottom, 18)
            ForEach(strategy.written.filter { $0 != .mantra && $0 != .notes }, id: \.self) { line in
                Rule()
                StrategyLine(strategy: strategy, line: line, size: 21).padding(.top, 9).padding(.bottom, 13)
            }
            Spacer(minLength: 12)
            if let mantra = strategy.words[.mantra] {
                Words([.mine(mantra.ended)], size: 30)
                    .foregroundStyle(Color.panelInk)
                    .padding(.horizontal, 26).padding(.top, 20).padding(.bottom, 24)
                    .background(Color.panel)
                    .padding(.horizontal, -26)
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 28)
        .frame(width: width, alignment: .topLeading)
        .frame(minHeight: width * 1.25, alignment: .topLeading)
        .foregroundStyle(Color.ink)
        .background(Color.paper)
        .environment(\.dynamicTypeSize, .large)
        .environment(\.colorScheme, .light)
    }

    /// 1080 pixels wide, in a file named after the strategy.
    @MainActor static func file(_ strategy: Strategy) -> URL? {
        let renderer = ImageRenderer(content: StrategyPicture(strategy: strategy))
        renderer.scale = 3
        renderer.isOpaque = true
        guard let data = renderer.uiImage?.pngData() else { return nil }
        let name = strategy.name.map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined().split(separator: " ")
            .joined(separator: " ").prefix(60)
        let url = URL.temporaryDirectory.appending(path: "\(name.isEmpty ? "Strategy" : name).png")
        return (try? data.write(to: url, options: .atomic)).map { url }
    }
}

struct PicturePage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @State private var file: URL?
    @State private var failed = false

    var body: some View {
        Screen {
            BackBar(to: pit.playbook.strategy(id)?.name ?? "Strategy", back: { pit.open(.strategy(id)) }) {}
            PlaybookTitle(name: "One page to keep", note: "Only the words of the strategy. No trades, no name.")
        } content: {
            PlaybookGround {
                if let file, let image = UIImage(contentsOfFile: file.path) {
                    Image(uiImage: image).resizable().scaledToFit()
                        .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1) }
                        .accessibilityLabel("A picture of this strategy")
                        .padding(.horizontal, 12)
                } else if failed {
                    PlaybookWords(title: "The picture couldn’t be made", text: "This iPhone may be full.")
                }
            }
        } panel: {
            if let file {
                ShareLink(item: file) {
                    Text("Save, send or print").font(.pitButton(19)).lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, minHeight: 54).foregroundStyle(Color.buttonInk).background(
                            Color.button
                        ).contentShape(Rectangle())
                }
                .buttonStyle(Pressed()).padding(.bottom, 4)
            }
        }
        .task {
            file = pit.playbook.strategy(id).flatMap { StrategyPicture.file($0) }
            failed = file == nil
        }
    }
}
