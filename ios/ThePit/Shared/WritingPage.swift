import SwiftUI

/// A page for writing one thing. It opens with a few thin words, and the trader finishes the sentence in bold.
struct WritingPage<Panel: View>: View {
    /// Stands at the top left when there is no step to go back to.
    let name: String
    let opening: String
    /// Shown in gray until something is typed.
    let example: String
    @Binding var text: String
    let limit: Int
    var note: String?
    var back: (() -> Void)?
    let cancel: () -> Void
    @ViewBuilder var panel: Panel

    var body: some View {
        VStack(spacing: 0) {
            top
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Words([.app(opening)], size: 40)
                    LargeTextField(example: example, text: $text, limit: limit)
                    if let note {
                        Text(note)
                            .font(.pitLabel(17)).foregroundStyle(Color.soft)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 14)
                    }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
            }
            // The keyboard is the whole point of the page, so reading back up must not close it.
            .scrollDismissesKeyboard(.never)
            Tray { panel }
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper.ignoresSafeArea())
    }

    private var top: some View {
        HStack {
            if let back {
                Button("Back", action: back).buttonStyle(Reach())
            } else {
                Text(name)
            }
            Spacer()
            Button("Cancel", action: cancel).buttonStyle(Reach(.trailing))
        }
        .font(.pitLabel(15)).foregroundStyle(Color.soft)
        .frame(minHeight: 44)
        .padding(.horizontal, 24)
    }
}

/// Typing straight onto the page. The words get smaller as there are more of them.
private struct LargeTextField: View {
    let example: String
    @Binding var text: String
    let limit: Int
    @FocusState private var isFocused: Bool

    private var size: CGFloat {
        switch text.count {
        case ..<32: 40
        case ..<80: 30
        default: 20
        }
    }

    var body: some View {
        TextField("", text: $text, prompt: Text(example).foregroundStyle(Color.soft), axis: .vertical)
            .font(.pitBold(size)).tracking(-0.025 * size)
            .tint(Color.mark)
            .focused($isFocused)
            .submitLabel(.done)
            .onChange(of: text) { _, typed in
                // It is one sentence, so Return doesn't start a new line.
                let oneLine = typed.replacingOccurrences(of: "\n", with: "")
                let allowed = String(oneLine.prefix(limit))
                if allowed != typed { text = allowed }
            }
            .accessibilityLabel(example)
            .onAppear { isFocused = true }
    }
}
