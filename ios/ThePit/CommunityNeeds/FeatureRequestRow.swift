import SwiftUI

/// One request in the list. The box at the left counts votes, and a tap there adds mine. The rest opens it.
struct FeatureRequestRow: View {
    let request: FeatureRequest
    @Environment(Pit.self) private var pit

    var body: some View {
        Block {
            HStack(spacing: 0) {
                VoteBox(request: request)
                Color.line.frame(width: 1).accessibilityHidden(true)
                Button {
                    pit.floor.open(.featureRequest(request.id))
                } label: {
                    words
                }
                .buttonStyle(Pressed())
                .accessibilityHint("Opens it")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(request.title)
                .font(.pitButton(19)).tracking(-0.2)
                .foregroundStyle(Color.ink)
            (Text(whoAsked) + Text(whereItStands).font(.pitButton(15)).foregroundColor(.ink))
                .font(.pitLabel(15))
                .foregroundStyle(Color.soft)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var whoAsked: String {
        request.authorID == pit.floor.me?.id ? "I asked" : "\(request.shownAuthor) asked"
    }

    /// Nothing while it only waits, because most of them do.
    private var whereItStands: String {
        request.status == .open ? "" : " · \(request.status.label)"
    }
}

/// How many want it. It fills in once I do.
private struct VoteBox: View {
    let request: FeatureRequest
    @Environment(Pit.self) private var pit

    var body: some View {
        if request.status.acceptsVotes {
            Button {
                pit.toggleVote(for: request)
            } label: {
                count(under: "Me too", ink: .ink, paper: .card)
                    .overlay {
                        count(under: "Me too", ink: .onInk, paper: .on)
                            .mask { Filling(amount: request.hasMyVote ? 1 : 0) }
                    }
                    .animation(.easeOut(duration: 0.3), value: request.hasMyVote)
                    .contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            .sensoryFeedback(.selection, trigger: request.hasMyVote)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(request.voteLabel)
            .accessibilityAddTraits(request.hasMyVote ? [.isButton, .isSelected] : .isButton)
        } else {
            count(under: "wanted it", ink: .ink, paper: .card)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(request.voteCount) wanted it")
                .accessibilityAddTraits(.isStaticText)
        }
    }

    private func count(under label: String, ink: Color, paper: Color) -> some View {
        VStack(spacing: 0) {
            Text("\(request.voteCount)")
                .font(.pitButton(24)).tracking(-0.5).monospacedDigit()
                .contentTransition(.numericText())
            Text(label).font(.pitButton(13))
        }
        .lineLimit(1).minimumScaleFactor(0.5)
        .padding(.horizontal, 6)
        .frame(width: 76)
        .frame(maxHeight: .infinity)
        .foregroundStyle(ink)
        .background(paper)
    }
}

extension FeatureRequest {
    /// The website let people have no name.
    var shownAuthor: String { authorName.isEmpty ? "Someone" : authorName }
    var voteLabel: String { voteCount == 0 ? "Me too" : "Me too \(voteCount)" }
}
