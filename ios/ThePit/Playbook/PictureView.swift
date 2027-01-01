import SwiftUI

/// A strategy as one page to save, send or print. Mostly white, so it prints without soaking the paper.
struct StrategyPicture: View {
    let strategy: Strategy
    private let width: CGFloat = 360

    var body: some View {
        let inside = width - 52
        let name = SentenceLayout([.mine(strategy.name)], in: CGSize(width: inside, height: 190), largest: 76)
        VStack(alignment: .leading, spacing: 0) {
            SentenceView(phrases: [.mine(strategy.name)], largest: name.size, ink: .pit)
                .frame(width: inside, height: name.height)
                .padding(.bottom, 18)
            ForEach(strategy.written.filter { $0 != .mantra && $0 != .notes }, id: \.self) { line in
                Rule()
                StrategyLine(strategy: strategy, line: line, size: 21).padding(.top, 9).padding(.bottom, 13)
            }
            Spacer(minLength: 12)
            if let mantra = strategy.words[.mantra] {
                Words([.mine(mantra.ended)], size: 30)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 26).padding(.top, 20).padding(.bottom, 24)
                    .background(Color.pit)
                    .padding(.horizontal, -26)
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 28)
        .frame(width: width, alignment: .topLeading)
        .frame(minHeight: width * 1.25, alignment: .topLeading)
        .foregroundStyle(Color.pit)
        .background(.white)
        .environment(\.dynamicTypeSize, .large)
        .environment(\.colorScheme, .light)
    }

    /// 1080 pixels wide, in a file named after the strategy.
    @MainActor static func file(_ strategy: Strategy) -> URL? {
        let renderer = ImageRenderer(content: StrategyPicture(strategy: strategy))
        renderer.scale = 3
        renderer.isOpaque = true
        guard let data = renderer.uiImage?.pngData() else { return nil }
        let name = strategy.name.map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined().split(separator: " ").joined(separator: " ").prefix(60)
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
            TopBar(left: "My strategy on one page") { Button("Done") { pit.open(.strategy(id)) }.frame(minWidth: 44, minHeight: 44, alignment: .trailing) }
        } content: {
            ScrollView {
                if let file, let image = UIImage(contentsOfFile: file.path) {
                    Image(uiImage: image).resizable().scaledToFit()
                        .overlay { Rectangle().strokeBorder(Color.pit, lineWidth: 1.5) }
                        .accessibilityLabel("A picture of this strategy")
                        .padding(.horizontal, 24).padding(.bottom, 20)
                } else if failed {
                    Words([.mine("The picture couldn’t be made."), .app("This iPhone may be full.")], size: 40).padding(.horizontal, 24)
                }
            }
        } panel: {
            if let file {
                ShareLink(item: file) {
                    Text("Save, send or print").font(.pitBold(36)).tracking(-0.9).lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(Pressed())
            }
            Text("Only the words of the strategy. No trades, no name.").font(.pitLabel(16)).padding(.bottom, 10)
            Rule(faint: true)
        }
        .task {
            file = pit.playbook.strategy(id).flatMap { StrategyPicture.file($0) }
            failed = file == nil
        }
    }
}
