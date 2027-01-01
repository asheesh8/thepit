import SwiftUI

/// On somebody else's page: one row that opens why they trade and what shaped them. Not there when they wrote neither.
struct PersonDetailsBlock: View {
    let person: FloorPerson
    @Environment(Pit.self) private var pit

    var body: some View {
        let details = pit.floor.profileDetails.details(of: person.id) ?? ProfileDetails()
        if !details.why.isEmpty {
            row("Why \(person.name) trades")
        } else if !details.links.isEmpty {
            row("What shaped \(person.name)")
        }
    }

    private func row(_ name: String) -> some View {
        Block {
            BlockRow(name: name) { pit.floor.open(.resourceLinks(of: person.id, name: person.name)) }
        }
    }
}

/// Two rows for a `Block` on my page: why I trade, and my badges.
struct WhyAndBadgesRows: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let earnedCount = Badge.all(in: pit.ledger.book).highestEarned.count
        BlockRow(name: "Why I trade") { pit.page = .whyITrade }
        Hair()
        BlockRow(name: "Badges", value: earnedCount == 0 ? "" : "\(earnedCount) earned") { pit.page = .badges }
    }
}
