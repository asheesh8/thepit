import SwiftUI

/// What Pit Boss said.
struct BossReply: View {
    /// A page that opens from the answer.
    private enum Detail {
        case reason(PitBoss.Reason)
        case whatItRead

        var title: String {
            switch self {
            case .reason(let reason): reason.label
            case .whatItRead: "What it read"
            }
        }

        func text(in critique: PitBoss.Critique) -> String {
            switch self {
            case .reason(let reason): reason.text
            case .whatItRead: critique.words
            }
        }
    }

    let critique: PitBoss.Critique
    let backTo: String
    /// It came in while this page was open, so its parts arrive one after another.
    let isNew: Bool
    /// Says that the trade or day was changed after this was written. Nil when it wasn't.
    let changedNote: String?
    let back: () -> Void
    let askAgain: () -> Void
    let forget: () -> Void

    @Environment(Pit.self) private var pit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How many pieces are on the page: the verdict, then next time, then the reasons.
    @State private var shownCount = 0
    @State private var isConfirmingDelete = false
    @State private var openDetail: Detail?

    var body: some View {
        // A stack, not a group, so opening a reason doesn't start the answer over.
        ZStack {
            if let openDetail {
                detailPage(openDetail)
            } else if let parts = critique.parts {
                critiquePage(parts)
            } else {
                helpPage
            }
        }
        .confirmationDialog("Delete this answer?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete it", role: .destructive, action: forget)
        }
        .task { await bringInParts() }
    }

    /// The advice first. The reasons open, and everything else is under the three squares.
    private func critiquePage(_ parts: PitBoss.Parts) -> some View {
        BossPage(
            to: backTo,
            back: back,
            note: "Pit Boss",
            title: parts.verdict,
            titleSize: 50,
            isTitleShown: shownCount > 0
        ) {
            MoreMenu {
                Button("What it read") { open(.whatItRead) }
                deleteChoice
            }
        } content: {
            Block { BossText(parts.nextTime, label: "Next time", size: 22) }
                .opacity(shownCount > 1 ? 1 : 0)
            reasonRows(parts.reasons)
                .opacity(shownCount > 2 ? 1 : 0)
            if let changedNote { BossNote(changedNote) }
            BossNote("An AI wrote this. It can be wrong, and it isn’t financial advice.")
            notSavedNote
        } panel: {
            if changedNote != nil {
                Main(label: "Ask again", carries: false, action: askAgain).padding(.bottom, 8)
            }
        }
    }

    private var deleteChoice: some View {
        Button("Delete this answer", role: .destructive) { isConfirmingDelete = true }
    }

    private func reasonRows(_ reasons: [PitBoss.Reason]) -> some View {
        Block {
            ForEach(Array(reasons.enumerated()), id: \.offset) { index, reason in
                if index > 0 { Hair() }
                BlockRow(name: reason.label) { open(.reason(reason)) }
            }
        }
    }

    /// No critique, so no labels and no verdict. The trader may need help, so nothing here waits to appear,
    /// and the people to call are the only thing to tap.
    private var helpPage: some View {
        let words = critique.openingAndRest
        return BossPage(to: backTo, back: back, title: words.opening, titleSize: 28) {
            MoreMenu { deleteChoice }
        } content: {
            if !words.rest.isEmpty { Block { BossText(words.rest) } }
            BossHelp()
            BossNote("Pit Boss is an AI. Nobody at \(Bundle.main.appName) has read this.")
            notSavedNote
        } panel: {
            EmptyView()
        }
    }

    private func detailPage(_ detail: Detail) -> some View {
        BossPage(to: "Pit Boss", back: { open(nil) }, title: detail.title) {
            Block { BossText(detail.text(in: critique), size: 22) }
        } panel: {
            EmptyView()
        }
    }

    @ViewBuilder private var notSavedNote: some View {
        if pit.boss.saveFailed { BossNote("This iPhone is full or locked, so this answer isn’t saved.") }
    }

    private func open(_ detail: Detail?) {
        pit.motion.cross()
        openDetail = detail
    }

    /// The words stay where they are and come up one after another: the verdict, next time, the reasons.
    private func bringInParts() async {
        guard isNew, !reduceMotion, critique.parts != nil else {
            shownCount = .max
            return
        }
        for count in 1...3 {
            withAnimation(.easeOut(duration: 0.3)) { shownCount = count }
            // Sleep only fails when the page is closed, and then nobody is looking.
            try? await Task.sleep(for: .milliseconds(450))
        }
    }
}
