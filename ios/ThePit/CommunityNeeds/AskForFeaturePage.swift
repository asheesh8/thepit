import SwiftUI

/// Asking for something, in two short steps: what it is, and why it would help.
struct AskForFeaturePage: View {
    private enum Step { case title, reason }

    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var step = Step.title
    @State private var title = ""
    @State private var reason = ""
    @State private var isSending = false

    private var needs: CommunityNeeds { pit.floor.communityNeeds }

    var body: some View {
        Group {
            switch step {
            case .title: titlePage
            case .reason: reasonPage
            }
        }
        .modifier(Settles(by: 0))
    }

    private var titlePage: some View {
        WritingPage(
            name: "Ask for something",
            opening: "I need",
            example: "to filter my log",
            text: $title,
            limit: FeatureRequest.longestTitle,
            cancel: leave
        ) {
            if let earlier = needs.requestLike(title) {
                alreadyAsked(earlier)
            }
            Main(label: "Next") { step = .reason }
                .disabled(title.trimmed.isEmpty)
                .padding(.bottom, 12)
        }
    }

    private var reasonPage: some View {
        WritingPage(
            name: "Ask for something",
            opening: "It would help me because",
            example: "I trade London",
            text: $reason,
            limit: FeatureRequest.longestReason,
            back: { step = .title },
            cancel: leave
        ) {
            Main(label: sendLabel, action: send)
                .disabled(isSending)
                .padding(.bottom, 12)
        }
    }

    private var sendLabel: String {
        if isSending { return "Asking" }
        return reason.trimmed.isEmpty ? "Ask without a reason" : "Ask for it"
    }

    private func alreadyAsked(_ earlier: FeatureRequest) -> some View {
        Button {
            pit.floor.open(.featureRequest(earlier.id))
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Already asked for. Is this it?").font(.pitLabel(15))
                Text(earlier.title).font(.pitButton(20)).lineLimit(2).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .padding(.bottom, 12)
    }

    private func send() {
        guard !isSending else { return }
        isSending = true
        Task {
            let worked = await pit.floor.attempt {
                try await needs.ask(for: title.trimmed, because: reason.trimmed)
            }
            isSending = false
            if worked { leave() }
        }
    }
}
