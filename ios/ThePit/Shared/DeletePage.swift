import SwiftUI

/// Something that is explained in a block: a small name, then plain words. Only the part that decides it is bold.
struct Explained: View {
    let name: String
    var first = ""
    let rest: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.pitLabel(13)).foregroundStyle(Color.soft)
            (Text(first).font(.pitButton(17))
                + Text(first.isEmpty || rest.isEmpty ? rest : " " + rest).font(
                    .custom(PitFont.regular, size: 17, relativeTo: .body)
                ))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

/// Before anything is deleted for good: what goes, what stays, then hold.
struct DeletePage: View {
    let title: String
    let goes: String
    let stays: String
    let cancel: () -> Void
    let done: () -> Void
    @State private var letGo = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Cancel", action: cancel).font(.pitButton(17)).buttonStyle(Reach(.trailing))
            }
            .padding(.horizontal, 24).modifier(Arrives(part: .bar))
            ScrollUnderBar {
                VStack(alignment: .leading, spacing: 18) {
                    LargeTitle(text: title, size: 44).padding(.horizontal, 24)
                    Block {
                        Explained(name: "What goes", rest: goes)
                        Hair()
                        Explained(name: "What stays", rest: stays)
                    }
                }
                .padding(.top, 6).padding(.bottom, 20)
            }
            .modifier(Arrives(part: .page))
            if letGo {
                Button("Can’t hold? Tap here instead", action: done).font(.pitLabel(17)).frame(
                    maxWidth: .infinity,
                    minHeight: 48
                )
            }
            HoldPanel(label: "Hold to delete", slipped: { letGo = true }, done: done)
        }
        .foregroundStyle(Color.ink)
        .background { Paper() }
    }
}
