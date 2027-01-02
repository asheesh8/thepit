import SwiftUI

/// The first keyboard takes a moment to load and holds everything up, so the page shows first.
@MainActor func keyboard(_ motion: Motion) async {
    try? await Task.sleep(for: .seconds(motion.moving ? 0.4 * Motion.pace : 0.05))
}

/// Sign in, make an account and forgot password all look like this: what I get, the boxes to fill in, one button.
struct FormPage<Fields: View, Others: View>: View {
    let to: String
    let back: () -> Void
    let title: String
    let gives: String
    var problem: String?
    let button: String
    var ready = true
    /// The last box is being typed in, so the button under it comes into sight above the keyboard.
    var nearEnd = false
    let action: () -> Void
    @ViewBuilder var fields: Fields
    @ViewBuilder var others: Others
    @Environment(Motion.self) private var motion: Motion?

    var body: some View {
        VStack(spacing: 0) {
            BackBar(to: to, back: back) { EmptyView() }.modifier(Arrives(part: .bar))
            ScrollViewReader { page in
                ScrollUnderBar {
                    VStack(alignment: .leading, spacing: 10) {
                        LargeTitle(text: title, size: 36)
                        Text(gives).font(.custom(PitFont.regular, size: 18, relativeTo: .body)).fixedSize(
                            horizontal: false,
                            vertical: true
                        ).padding(.bottom, 8)
                        fields
                        if let problem {
                            Text(problem).font(.pitButton(17)).fixedSize(horizontal: false, vertical: true).padding(
                                .vertical,
                                2
                            )
                        }
                        PanelButton(label: button, action: action).disabled(!ready).opacity(ready ? 1 : 0.45).padding(
                            .bottom,
                            8
                        ).id("button")
                        others
                    }
                    .padding(.horizontal, 24).padding(.top, 6).padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
                .task(id: nearEnd) {
                    guard nearEnd else { return }
                    // Once the keyboard is up, or there is nothing to get clear of.
                    try? await Task.sleep(for: .seconds(0.35))
                    if !Task.isCancelled {
                        withAnimation(.easeOut(duration: 0.2)) { page.scrollTo("button", anchor: .bottom) }
                    }
                }
            }
            .modifier(Arrives(part: .page))
        }
        .foregroundStyle(Color.ink)
        .background {
            Paper()
            // There is no panel here, so the one on the page before slides out at the bottom.
            Color.clear.ignoresSafeArea().onGeometryChange(for: CGFloat.self) {
                $0.frame(in: .global).maxY
            } action: {
                motion?.panel = $0
            }
        }
        .onChange(of: problem) { _, new in if let new { AccessibilityNotification.Announcement(new).post() } }
    }
}

/// A second choice under the button.
struct OtherWay: View {
    let label: String
    var edge = Alignment.leading
    let action: () -> Void
    var body: some View {
        Button(action: action) { Text(label).font(.pitButton(17)).underline() }.buttonStyle(Reach(edge))
    }
}
