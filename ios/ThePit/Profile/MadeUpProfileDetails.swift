#if DEBUG
import Foundation

/// Made-up whys and links, for trying the app out and for tests. Nothing leaves the phone.
@MainActor final class MadeUpProfileDetails: ProfileDetailsService {
    private let me: UUID
    private var myDetails = ProfileDetails()

    init(me: UUID) {
        self.me = me
    }

    /// Everyone but the trader has the same page.
    private let detailsOfEveryoneElse = ProfileDetails(
        why: "to be home when my daughter gets out of school",
        links: [
            ResourceLink(
                id: UUID(),
                title: "The 2022 mentorship, all of it, twice",
                address: "https://www.youtube.com/",
                category: .mentorship
            ),
            ResourceLink(
                id: UUID(),
                title: "Trading in the Zone",
                address: "https://www.goodreads.com/",
                category: .psychology
            ),
            ResourceLink(
                id: UUID(),
                title: "The economic calendar I check first",
                address: "https://www.bls.gov/schedule/",
                category: .tools
            ),
        ]
    )

    func loadDetails(of person: UUID) async throws -> ProfileDetails? {
        person == me ? myDetails : detailsOfEveryoneElse
    }

    func showWhy(_ why: String) async throws {
        try MadeUpWordFilter.check(why)
        myDetails.why = why
    }

    func addLink(_ title: String, to address: URL, as category: ResourceLink.Category, position: Int) async throws {
        try MadeUpWordFilter.check(title)
        myDetails.links.append(
            ResourceLink(id: UUID(), title: title, address: address.absoluteString, category: category)
        )
    }

    func removeLink(_ id: UUID) async throws {
        myDetails.links.removeAll { $0.id == id }
    }
}
#endif
