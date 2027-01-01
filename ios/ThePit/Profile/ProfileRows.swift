import SwiftUI

/// On somebody else's page: why they trade, and what shaped them. Not there at all when they wrote neither.
struct PersonDetailsBlock: View {
    let person: FloorPerson
    @Environment(Pit.self) private var pit

    var body: some View {
        let details = pit.floor.profileDetails.details(of: person.id) ?? ProfileDetails()
        let hasWhy = !details.why.isEmpty
        let hasLinks = !details.links.isEmpty
        if hasWhy || hasLinks {
            Block {
                if hasWhy {
                    BlockRow(name: "Why \(person.name) trades", value: details.why.asItsOwnSentence, style: .over)
                }
                if hasWhy && hasLinks { Hair() }
                if hasLinks {
                    BlockRow(name: "What shaped \(person.name)", value: details.links.count.of("link")) {
                        pit.floor.open(.resourceLinks(of: person.id, name: person.name))
                    }
                }
            }
        }
    }
}

/// On my own page: the same two things, where I change them, and my badges, which only I see.
struct MyDetailsRows: View {
    let me: FloorMe
    @Environment(Pit.self) private var pit

    var body: some View {
        let details = pit.floor.profileDetails.details(of: me.id)
        VStack(spacing: 0) {
            BlockRow(name: "Why I trade", value: whoSeesMyWhy(details)) { pit.page = .whyITrade }
            Hair()
            BlockRow(name: "What shaped me", value: details?.links.count.of("link") ?? "") {
                pit.floor.open(.resourceLinks(of: me.id, name: me.name))
            }
            Hair()
            BadgesRow()
        }
        .task(id: me.id) {
            // The rows work without it. They only say less.
            try? await pit.floor.profileDetails.load(me.id)
        }
    }

    private func whoSeesMyWhy(_ details: ProfileDetails?) -> String {
        if details?.why.isEmpty == false { return "On my page" }
        return pit.store.why == nil ? "Not written" : "Only I see it"
    }
}

struct BadgesRow: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let earnedCount = Badge.all(in: pit.ledger.book).filter(\.isEarned).count
        BlockRow(name: "My badges", value: "\(earnedCount) of \(Badge.Kind.allCases.count)") { pit.page = .badges }
    }
}

private extension String {
    /// "to buy a house" stands alone as "To buy a house."
    var asItsOwnSentence: String { prefix(1).uppercased() + dropFirst().description.ended }
}

// MARK: Getting back

/// Why I trade and Badges open from Settings, and from my page on the Floor. They go back to where they were opened.
extension Pit {
    /// Settings can't be opened from the Floor or from Chats, so there it was my page.
    private var cameFromMyPage: Bool { tab == .floor || tab == .chats }

    var profileWayBackName: String { cameFromMyPage ? "My page" : "Settings" }

    func leaveProfilePage() {
        page = cameFromMyPage ? .tabs : .settings
    }
}
