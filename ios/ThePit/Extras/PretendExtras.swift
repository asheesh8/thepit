#if DEBUG
import Foundation

/// Made-up requests and lists, for trying the app out and for tests. Nothing leaves the phone.
@MainActor final class PretendExtras: ExtrasHome {
    private var list = NeedsList(owner: ProcessInfo.processInfo.arguments.contains("-owner"))
    private var mine = ProfileExtras()

    init() {
        func need(_ name: String, _ title: String, _ details: String, _ status: Need.Status, _ votes: Int, days: Double, mine: Bool = false) -> Need {
            Need(id: UUID(), by: UUID(), name: name, title: title, details: details, status: status, at: Clock.now.addingTimeInterval(-days * 86_400), votes: votes, mine: mine)
        }
        list.needs = [
            need("dee_trades", "See my trades by session", "I think my New York trades are worse than London, but I can’t check it.", .building, 14, days: 9, mine: true),
            need("marcus", "Bring trades in from Topstep", "Typing twelve trades after a red day is the last thing I want to do.", .planned, 11, days: 6),
            need("lena_es", "A widget with what’s left today", "", .open, 6, days: 3),
            need("kofi", "Remind me to close the day", "I forget on the green days.", .open, 4, days: 1),
            need("marcus", "Chart pictures on a trade", "", .shipped, 9, days: 30),
            need("tobias", "Copy trades from someone else", "", .declined, 2, days: 20),
        ]
    }

    private func change(_ id: UUID, _ change: (inout Need) -> Void) { if let i = list.needs.firstIndex(where: { $0.id == id }) { change(&list.needs[i]) } }
    private func check(_ words: String) throws { if words.lowercased().contains("kys") { throw Server.Failure.broken(422) } }

    func needs() async throws -> NeedsList { list }
    func ask(_ title: String, because details: String) async throws -> UUID {
        try check(title + " " + details)
        let need = Need(id: UUID(), by: me ?? UUID(), name: "me_trading", title: title, details: details, at: Clock.now, votes: 1, mine: true)
        list.needs.append(need)
        return need.id
    }
    func want(_ need: UUID, on: Bool) async throws { change(need) { if $0.mine != on { $0.mine = on; $0.votes += on ? 1 : -1 } } }
    func set(_ need: UUID, _ status: Need.Status) async throws { change(need) { $0.status = status } }
    func remove(need: UUID) async throws { list.needs.removeAll { $0.id == need } }

    /// Everyone but the trader has the same made-up page.
    func extras(of person: UUID) async throws -> ProfileExtras? { person == me ? mine : others }
    var me: UUID?
    private let others = ProfileExtras(why: "to be home when my daughter gets out of school", links: [
        ShelfLink(id: UUID(), title: "The 2022 mentorship, all of it, twice", url: "https://www.youtube.com/", category: .mentorship),
        ShelfLink(id: UUID(), title: "Trading in the Zone", url: "https://www.goodreads.com/", category: .psychology),
        ShelfLink(id: UUID(), title: "The economic calendar I check first", url: "https://www.bls.gov/schedule/", category: .tools),
    ])
    func show(why: String) async throws { try check(why); mine.why = why }
    func add(link title: String, _ address: URL, _ category: ShelfLink.Category, place: Int) async throws {
        try check(title)
        mine.links.append(ShelfLink(id: UUID(), title: title, url: address.absoluteString, category: category))
    }
    func remove(link: UUID) async throws { mine.links.removeAll { $0.id == link } }
}
#endif
