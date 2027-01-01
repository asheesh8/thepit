import SwiftUI

/// Pictures seen once are kept until the app is closed, so a page that opens has them at once.
@MainActor enum PictureBox {
    private static let box: NSCache<NSString, UIImage> = { let box = NSCache<NSString, UIImage>(); box.totalCostLimit = 120_000_000; return box }()
    private static func key(_ url: URL, _ side: CGFloat) -> NSString { "\(Int(side)) \(url.absoluteString)" as NSString }

    static func kept(_ url: URL, _ side: CGFloat) -> UIImage? { box.object(forKey: key(url, side)) }

    /// No larger than it is shown. Someone's photo can be five megabytes.
    static func load(_ url: URL, _ side: CGFloat) async -> UIImage? {
        if let old = kept(url, side) { return old }
        guard let (data, answer) = try? await URLSession.shared.data(from: url), (answer as? HTTPURLResponse)?.statusCode ?? 200 == 200, let full = UIImage(data: data) else { return nil }
        let share = min(1, side / max(full.size.width, full.size.height, 1))
        let size = CGSize(width: max(1, full.size.width * share), height: max(1, full.size.height * share))
        guard let image = await full.byPreparingThumbnail(ofSize: size) else { return nil }
        box.setObject(image, forKey: key(url, side), cost: Int(size.width * size.height * 4))
        return image
    }
}

/// A picture from our own server. Nothing jumps when it comes: it fades in, and the page makes room for it.
struct Loaded<Shown: View, Waiting: View>: View {
    let url: URL
    /// The longest side it is shown at, in pixels.
    let side: CGFloat
    @ViewBuilder let shown: (Image) -> Shown
    @ViewBuilder let waiting: () -> Waiting
    @State private var found: (url: URL, image: UIImage)?

    var body: some View {
        let image = found.flatMap { $0.url == url ? $0.image : nil } ?? PictureBox.kept(url, side)
        ZStack { if let image { shown(Image(uiImage: image)).transition(.opacity) } else { waiting() } }
            .task(id: url) {
                guard PictureBox.kept(url, side) == nil, let new = await PictureBox.load(url, side) else { return }
                withAnimation(.settle) { found = (url, new) }
            }
    }
}

/// Someone's face, square, printed in the page's one color. Their first letter until they add a photo.
struct Photo: View {
    let name: String
    let address: String?
    let size: CGFloat
    var ink = Color.ink, paper = Color.paper

    var body: some View {
        ZStack {
            ink
            Text(name.first.map { $0.uppercased() } ?? "").font(.pitBold(size * 0.6)).foregroundStyle(paper)
            if let url = Pictures.url(address) {
                Loaded(url: url, side: size * 3) { image in
                    // White where the picture is light, red where it is dark.
                    ZStack { Color.shade; image.resizable().scaledToFill().grayscale(1).contrast(1.15).blendMode(.screen) }.compositingGroup()
                } waiting: { Color.clear }
            }
        }
        .frame(width: size, height: size).clipped().accessibilityHidden(true)
    }
}

/// A chart, from one edge of the screen to the other and in its own colors, because green and red mean something on it.
struct Chart: View {
    let url: URL
    let name: String
    var ink = Color.ink
    /// A tall screenshot would push everything else off the feed.
    var tallest: CGFloat?

    var body: some View {
        Loaded(url: url, side: 1600) { image in
            image.resizable().scaledToFit().frame(maxWidth: .infinity).fixedSize(horizontal: false, vertical: true).frame(maxHeight: tallest, alignment: .top).clipped()
        } waiting: { ink.opacity(0.12).frame(height: 230) }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore).accessibilityLabel("A picture \(name) added").accessibilityAddTraits(.isImage)
    }
}
