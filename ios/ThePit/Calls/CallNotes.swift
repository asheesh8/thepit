import SwiftUI

// MARK: Notes

/// Where I write during the call. The call goes on.
struct NotesPage: View {
    let done: () -> Void
    @Environment(Pit.self) private var pit
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var calls = pit.calls
        VStack(spacing: 0) {
            BackBar(to: "Call", back: done) { EmptyView() }
            TitleBar(title: "My notes", note: calls.call.map { "Call with \($0.room.name)" }) { EmptyView() }
            Hair()
            TextField(
                "",
                text: $calls.notes,
                prompt: Text("What do I want to remember?").foregroundStyle(Color.soft),
                axis: .vertical
            )
            .font(.custom(PitFont.regular, size: 21, relativeTo: .body)).tint(Color.panelMark)
            .focused($focused)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.card).contentShape(Rectangle()).onTapGesture { focused = true }
            .accessibilityLabel("Call notes")
            // A chat message holds 2,000, and the heading needs some of it.
            .onChange(of: calls.notes) { _, new in if new.count > 1900 { calls.notes = String(new.prefix(1900)) } }
            Hair()
            Text("Only I can see this. After the call I can send it to the chat.").font(.pitLabel(15)).foregroundStyle(
                Color.soft
            ).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.vertical, 12)
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper.ignoresSafeArea())
        .onAppear { focused = true }
    }
}

/// After the call: the notes go to the chat or nowhere.
struct KeptNotes: View {
    let notes: Calls.Notes
    @Environment(Pit.self) private var pit

    private var with: String {
        guard let lasted = notes.lasted else { return "With \(notes.room.name)" }
        return lasted < 60
            ? "Under a minute with \(notes.room.name)" : "\(Int(lasted / 60).of("minute")) with \(notes.room.name)"
    }

    var body: some View {
        let calls = pit.calls
        CallPage {
            VStack(spacing: 0) {
                TitleBar(title: "Call over", note: with) { EmptyView() }
                Hair()
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        BlockTitle(title: "My notes")
                        Block {
                            Text(notes.words).font(.custom(PitFont.regular, size: 19, relativeTo: .body)).fixedSize(
                                horizontal: false,
                                vertical: true
                            ).padding(14)
                        }
                        Text("Only I can see this unless I send it.").font(.pitLabel(15)).foregroundStyle(Color.soft)
                            .padding(.horizontal, 26)
                        if let problem = calls.problem { CallWarning(words: problem).padding(.horizontal, 26) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
                }
                .background(Color.ground)
            }
        } panel: {
            VStack(spacing: 10) {
                PanelButton(label: calls.sending ? "Sending" : "Send it to the chat") {
                    Task { await calls.send(notes) }
                }.disabled(calls.sending)
                PanelButton(label: "Throw it away", filled: false) { calls.throwAway(notes) }.disabled(calls.sending)
            }
            .padding(.bottom, 8)
        }
    }
}
