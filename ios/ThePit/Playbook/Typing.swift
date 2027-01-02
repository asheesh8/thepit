import SwiftUI

/// Room to type more than one line, with ready words underneath.
struct Typing: View {
    let label: String
    @Binding var text: String
    var ideas: [String] = []
    @FocusState private var focused: Bool
    @Environment(Motion.self) private var motion: Motion?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField(
                "",
                text: $text,
                prompt: Text(label).foregroundStyle(Color.panelInk.opacity(0.8)),
                axis: .vertical
            )
            .font(.pitBold(26))
            .lineLimit(1...4)
            .tint(Color.panelMark)
            .focused($focused)
            .frame(minHeight: 48)
            .accessibilityLabel(label)
            .accessibilityIdentifier("typing")
            Rectangle().frame(height: 2).accessibilityHidden(true)
            if !ideas.isEmpty, text.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(ideas, id: \.self) { idea in
                            Button {
                                text = idea
                            } label: {
                                Text(idea).font(.pitLabel(17)).lineLimit(1).padding(.horizontal, 12).frame(
                                    minHeight: 44
                                )
                                .overlay { Rectangle().strokeBorder(Color.panelInk, lineWidth: 1.5) }.contentShape(
                                    Rectangle()
                                )
                            }
                            .buttonStyle(Pressed())
                        }
                    }
                    .padding(.horizontal, 24)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -24)
                .padding(.top, 10)
            }
        }
        // The words land first, then the keyboard comes.
        .task {
            try? await Task.sleep(for: .seconds(motion?.moving == true ? 0.6 * Motion.pace : 0.05))
            focused = true
        }
    }
}
