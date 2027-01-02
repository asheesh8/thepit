import SwiftUI

/// One request on a page of its own: who asked and when, why it would help, and where it stands.
struct FeatureRequestPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var isAskingToTakeDown = false
    @State private var isChoosingStatus = false
    /// The page is on its way out, so it shouldn't say that the request is gone.
    @State private var isTakingDown = false

    private var needs: CommunityNeeds { pit.floor.communityNeeds }

    var body: some View {
        let request = needs.request(id)
        VStack(spacing: 0) {
            FloorBar(more: request != nil) {
                if let request { choices(for: request) }
            }
            ScrollView {
                if let request {
                    RequestCard(request: request).padding(.vertical, 12)
                } else if needs.requests != nil, !isTakingDown {
                    Words([.app("This"), .mine("isn’t here"), .app("any more.")], size: 40)
                        .padding(.leading, 24).padding(.trailing, 20).padding(.top, 16)
                }
            }
            .background(Color.ground)
            .modifier(Settles())
            FloorTray {
                if let request {
                    VoteButton(request: request).padding(.bottom, 10)
                    Color.panelLine.frame(height: 1)
                }
            }
        }
        // Again after the report page closes, because a reported request is hidden from whoever reported it.
        .task(id: pit.floor.path.last?.page) {
            guard pit.floor.path.last?.page == .featureRequest(id) else { return }
            await pit.floor.attempt { try await needs.load() }
        }
        .confirmationDialog("Take this down?", isPresented: $isAskingToTakeDown, titleVisibility: .visible) {
            Button("Take it down", role: .destructive, action: takeDown)
        } message: {
            Text("Everyone’s “me too” goes with it.")
        }
        .confirmationDialog("Where does it stand?", isPresented: $isChoosingStatus, titleVisibility: .visible) {
            ForEach(FeatureRequest.Status.allCases, id: \.self) { status in
                Button(status.label) { setStatus(status) }
            }
        }
    }

    /// What is under the three squares.
    @ViewBuilder private func choices(for request: FeatureRequest) -> some View {
        let isMine = request.authorID == pit.floor.me?.id
        if needs.isOwner {
            Button("Change its status") { isChoosingStatus = true }
        }
        if isMine || needs.isOwner {
            Button("Take it down", role: .destructive) { isAskingToTakeDown = true }
        } else {
            Button("Report") {
                pit.floor.open(.report(Reported(.need, id, by: request.authorID, name: request.shownAuthor)))
            }
        }
    }

    private func setStatus(_ status: FeatureRequest.Status) {
        Task {
            await pit.floor.attempt { try await needs.setStatus(status, of: id) }
        }
    }

    private func takeDown() {
        isTakingDown = true
        Task {
            let worked = await pit.floor.attempt { try await needs.takeDown(id) }
            if worked { leave() } else { isTakingDown = false }
        }
    }
}

private struct RequestCard: View {
    let request: FeatureRequest
    @Environment(Pit.self) private var pit

    var body: some View {
        Block {
            Button {
                pit.floor.open(.person(request.authorID))
            } label: {
                Byline(name: request.shownAuthor, note: "Asked for this", at: request.askedAt)
                    .padding(.horizontal, 14).padding(.vertical, 11)
            }
            .buttonStyle(Pressed())
            .accessibilityHint("Opens their page")
            VStack(alignment: .leading, spacing: 10) {
                Text(request.title).font(.pitButton(26)).tracking(-0.5)
                if !request.reason.isEmpty {
                    Text(request.reason).font(.custom(PitFont.regular, size: 18, relativeTo: .body)).tracking(-0.1)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14).padding(.bottom, 14)
            Hair()
            StatusLine(status: request.status).padding(.horizontal, 14).frame(minHeight: 46)
        }
    }
}

/// Where it stands. The small square fills up as it gets closer.
private struct StatusLine: View {
    let status: FeatureRequest.Status

    var body: some View {
        HStack(spacing: 8) {
            Filling(amount: progress)
                .fill(Color.ink)
                .overlay { Rectangle().strokeBorder(Color.ink, lineWidth: 1.5) }
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
            Text(status.label).font(.pitButton(16)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private var progress: CGFloat {
        switch status {
        case .open, .declined: 0
        case .planned: 0.35
        case .building: 0.65
        case .shipped: 1
        }
    }
}

/// The same vote as in the list, as the page's one big button.
private struct VoteButton: View {
    let request: FeatureRequest
    @Environment(Pit.self) private var pit

    var body: some View {
        if request.status.acceptsVotes {
            FillButton(
                label: request.voteLabel,
                on: request.hasMyVote,
                ink: .panelInk,
                paper: .panel,
                size: 21,
                height: 58,
                wide: true
            ) { pit.toggleVote(for: request) }
        } else {
            Text("\(request.voteCount) wanted it").font(.pitButton(17)).frame(minHeight: 44)
        }
    }
}
