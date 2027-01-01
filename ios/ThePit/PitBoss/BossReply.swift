import SwiftUI

/// What Pit Boss said. What it read is one tap away.
struct BossReply: View {
    let critique: PitBoss.Critique
    let about: String
    let backTo: String
    /// It came in while this page was open, so its parts arrive one after another.
    let isNew: Bool
    /// The trade or day was changed after this was written.
    let isOutOfDate: Bool
    let back: () -> Void
    let askAgain: () -> Void
    let forget: () -> Void

    @Environment(Pit.self) private var pit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How many pieces are on the page: the verdict first, then each part.
    @State private var shownCount = 0
    @State private var isConfirmingDelete = false
    @State private var isShowingWhatItRead = false

    var body: some View {
        // A stack, not a group, so a look at what it read doesn't start the answer over.
        ZStack {
            if isShowingWhatItRead {
                whatItRead
            } else if let parts = critique.parts {
                critiquePage(parts)
            } else {
                helpPage
            }
        }
        .confirmationDialog("Delete what Pit Boss said?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete it", role: .destructive, action: forget)
        }
        .task { await bringInParts() }
    }

    private func critiquePage(_ parts: PitBoss.Parts) -> some View {
        BossPage(to: backTo, back: back, note: about, title: parts.verdict, isTitleShown: shownCount > 0) {
            Button("What it read") { showWhatItRead(true) }.buttonStyle(Reach(.trailing))
        } content: {
            Block {
                ForEach(Array(parts.labeled.enumerated()), id: \.offset) { index, part in
                    if index > 0 { Hair() }
                    BossText(part.text, label: part.label).opacity(shownCount > index + 1 ? 1 : 0)
                }
            }
            if isOutOfDate { BossNote("I’ve changed this since.") }
            BossNote(
                "An AI wrote this from my words alone. It can be wrong, and it isn’t financial advice. "
                    + "Other traders can’t see it."
            )
            notSavedNote
        } panel: {
            HStack(spacing: 10) {
                if isOutOfDate { PanelButton(label: "Ask again", action: askAgain) }
                deleteButton
            }
            .padding(.bottom, 8)
        }
    }

    /// No critique, so no headline and no labels. The trader may need help, so nothing here waits to appear.
    private var helpPage: some View {
        BossPage(to: backTo, back: back, title: nil) {
            Block { BossText(critique.paragraphs.joined(separator: "\n\n")) }
            BossHelp()
            BossNote("Pit Boss is an AI. Nobody at \(Bundle.main.appName) has read this.")
            notSavedNote
        } panel: {
            deleteButton.padding(.bottom, 8)
        }
    }

    private var whatItRead: some View {
        BossPage(to: "Pit Boss", back: { showWhatItRead(false) }, title: "What it read") {
            Block { BossText(critique.words) }
        } panel: {
            EmptyView()
        }
    }

    private var deleteButton: some View {
        PanelButton(label: "Delete it", filled: false) { isConfirmingDelete = true }
    }

    @ViewBuilder private var notSavedNote: some View {
        if pit.boss.saveFailed { BossNote("This iPhone is full or locked, so this answer isn’t saved.") }
    }

    private func showWhatItRead(_ show: Bool) {
        pit.motion.cross()
        isShowingWhatItRead = show
    }

    /// The words stay where they are and come up one part at a time.
    private func bringInParts() async {
        guard isNew, !reduceMotion, let parts = critique.parts else {
            shownCount = .max
            return
        }
        for count in 1...(parts.labeled.count + 1) {
            withAnimation(.easeOut(duration: 0.3)) { shownCount = count }
            // Sleep only fails when the page is closed, and then nobody is looking.
            try? await Task.sleep(for: .milliseconds(450))
        }
    }
}
