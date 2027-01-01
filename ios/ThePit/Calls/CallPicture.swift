import SwiftUI

/// Whoever is on camera stays in sight while I use the app, and can be dragged out of the way.
///
/// A page with something that must stay readable reports its empty part with `leavesRoomForCallPicture()`.
/// The picture then keeps to that part, and gets smaller to fit. Without enough room it isn't shown: the strip at
/// the top still says I'm on a call.
struct CallPicture: View {
    /// The empty part of the page below, from top to bottom. Nil on pages where the picture may cover anything.
    let room: ClosedRange<CGFloat>?
    let pageHeight: CGFloat

    @Environment(Pit.self) private var pit
    @State private var place = CGSize.zero
    @GestureState private var pull = CGSize.zero
    /// Width over height, once the first picture is in.
    @State private var shape = 1.6

    private static let gap: CGFloat = 8
    private static let border: CGFloat = 3
    private static let largestHeight: CGFloat = 146
    /// Anything lower is too small to recognize a face or a chart in.
    private static let smallestHeight: CGFloat = 64

    var body: some View {
        if let picture = pit.calls.pictureOverApp, height >= Self.smallestHeight {
            let size = size(of: picture)
            Video(track: picture.track, whole: picture.isScreen, onShape: { shape = $0 })
                .id(picture.id)
                .frame(width: size.width, height: size.height)
                .background(Color.panel)
                .padding(Self.border)
                .background(Color.card)
                .overlay { Rectangle().strokeBorder(Color.ink, lineWidth: 1) }
                .contentShape(Rectangle())
                .onTapGesture { pit.calls.isOpen = true }
                .offset(x: place.width + pull.width, y: place.height + pull.height)
                .gesture(drag)
                .accessibilityElement()
                .accessibilityLabel(picture.isScreen ? "Their screen" : "Their camera")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { pit.calls.isOpen = true }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 20)
                .padding(.bottom, distanceFromBottom)
        }
    }

    private var height: CGFloat {
        guard let room else { return Self.largestHeight }
        let free = room.upperBound - room.lowerBound - 2 * (Self.gap + Self.border)
        return min(Self.largestHeight, free)
    }

    private var distanceFromBottom: CGFloat {
        guard let room else { return 290 }
        return pageHeight - room.upperBound + Self.gap
    }

    private func size(of picture: Media.Picture) -> CGSize {
        guard picture.isScreen else { return CGSize(width: height * 104 / 146, height: height) }
        let width = min(190, height * shape)
        return CGSize(width: width, height: width / shape)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($pull) { now, pull, _ in pull = now.translation }
            .onEnded {
                place.width += $0.translation.width
                place.height += $0.translation.height
            }
    }
}

extension Calls {
    /// What the small picture shows while I look at something else: a shared screen first, then a face.
    var pictureOverApp: Media.Picture? {
        guard !isOpen, let pictures = (sound as? Media)?.pictures else { return nil }
        return pictures.first(where: \.isScreen) ?? pictures.first
    }
}

/// Where a page is empty, so the small picture of a call can stand there.
private struct CallPictureRoom: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

extension View {
    /// Put on the empty part of a page, such as the space between its words and its last line.
    func leavesRoomForCallPicture() -> some View {
        anchorPreference(key: CallPictureRoom.self, value: .bounds) { $0 }
    }

    /// Shows the small picture over this page, in the room the page leaves for it.
    func showsCallPicture() -> some View {
        overlayPreferenceValue(CallPictureRoom.self) { anchor in
            GeometryReader { page in
                let empty = anchor.map { page[$0] }
                CallPicture(room: empty.map { $0.minY...$0.maxY }, pageHeight: page.size.height)
            }
        }
    }
}
