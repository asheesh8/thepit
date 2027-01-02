import SwiftUI

/// What a group wants to keep: levels, plans, who said what. Everyone in it can change it.
struct SharedNotesPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var saved: String?
    @State private var text = ""
    @State private var word: String?
    @State private var working = false
    @State private var leaving = false
    @FocusState private var focused: Bool

    private var changed: Bool { saved != nil && text != saved }

    var body: some View {
        VStack(spacing: 0) {
            BackBar(
                to: pit.floor.chats?.first { $0.id == id }?.name ?? "Chat",
                back: { if changed { leaving = true } else { leave() } }
            ) { EmptyView() }
            TitleBar(title: "Notes we share") { EmptyView() }
            Hair()
            TextField(
                "",
                text: $text,
                prompt: Text(saved == nil ? "" : "Levels, plans, who said what.").foregroundStyle(Color.soft),
                axis: .vertical
            )
            .font(.custom(PitFont.regular, size: 21, relativeTo: .body)).tint(Color.panelMark)
            .focused($focused).disabled(saved == nil)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.card).contentShape(Rectangle()).onTapGesture { focused = true }
            .accessibilityLabel("Notes we share")
            .onChange(of: text) { _, new in if new.count > 5000 { text = String(new.prefix(5000)) } }
            FloorTray(tabs: false) {
                Text(word ?? "Everyone in the group can read and change this.").font(.pitLabel(15)).fixedSize(
                    horizontal: false,
                    vertical: true
                ).padding(.bottom, 12)
                PanelButton(label: working ? "Saving" : "Save it for everyone", action: save).disabled(
                    !changed || working
                ).opacity(changed ? 1 : 0.45).padding(.bottom, 8)
            }
        }
        .confirmationDialog("Leave without saving?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Leave without saving", role: .destructive) { leave() }
        }
        .foregroundStyle(Color.ink)
        .task { await load() }
    }

    private func load() async {
        guard saved == nil else { return }
        if pit.calls.pretends {
            saved = Self.pretend
            text = Self.pretend
            return
        }
        do {
            let found = try await pit.sync.asking { try await $0.sharedNotes(id, $1) }
            saved = found
            text = found
        } catch { word = Floor.words(for: error) }
    }

    private func save() {
        guard let old = saved, !working else { return }
        let new = text
        if pit.calls.pretends {
            saved = new
            word = "Saved."
            return
        }
        working = true
        focused = false
        Task {
            do {
                if let theirs = try await pit.sync.asking({ try await $0.save(sharedNotes: new, over: old, in: id, $1) }
                ) {
                    saved = theirs
                    text = theirs + "\n\n" + new
                    word =
                        "Someone else saved while I was writing. Theirs is first, mine is under it. Save again when it’s right."
                } else {
                    saved = new
                    word = "Saved."
                }
            } catch { word = Floor.words(for: error) }
            working = false
        }
    }

    private static let pretend = "Friday. Nobody trades the first five minutes.\n\nAsia low 21,140. London high 21,262."
}
