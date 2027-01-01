import SwiftUI

/// What the app knows about Community Needs, and about what people put on their pages beyond trades.
@MainActor @Observable
final class Extras {
    let home: ExtrasHome?
    var shelf = Need.Shelf.wanted
    private(set) var needs: [Need]?
    private(set) var owner = false
    private(set) var pages: [UUID: ProfileExtras] = [:]

    init(_ floor: FloorHome?) {
        if let live = floor as? ExtrasHome { home = live; return }
        #if DEBUG
        home = floor == nil ? nil : PretendExtras()
        #else
        home = nil
        #endif
    }

    /// Made-up pages need to know whose is whose.
    func arrived(_ me: UUID) {
        #if DEBUG
        (home as? PretendExtras)?.me = me
        #endif
    }

    func forget() { needs = nil; owner = false; pages = [:]; shelf = .wanted }

    /// Opened from Settings, on top of the Floor, because it needs the same account and the same signed rules.
    func open(from pit: Pit) {
        pit.show(.floor)
        pit.floor.path = []
        pit.floor.open(.needs)
    }

    // MARK: Needs

    func need(_ id: UUID) -> Need? { needs?.first { $0.id == id } }

    /// The list keeps its order while the trader is reading it, so nothing moves under a finger. New requests go on top.
    func loadNeeds() async throws {
        guard let list = try await home?.needs() else { return }
        let places = Dictionary(uniqueKeysWithValues: (needs ?? []).enumerated().map { ($1.id, $0) })
        owner = list.owner
        needs = list.needs.enumerated().sorted { (places[$0.element.id] ?? -1, $0.offset) < (places[$1.element.id] ?? -1, $1.offset) }.map(\.element)
    }

    /// Shows at once, and goes back if the server says no.
    func want(_ need: Need, _ floor: Floor) {
        guard let home else { return }
        let on = !need.mine
        mark(need.id, on)
        Task { if await !floor.attempt({ try await home.want(need.id, on: on) }) { mark(need.id, !on) } }
    }

    private func mark(_ id: UUID, _ on: Bool) { change(id) { if $0.mine != on { $0.mine = on; $0.votes = max(0, $0.votes + (on ? 1 : -1)) } } }
    func change(_ id: UUID, _ change: (inout Need) -> Void) { if let i = needs?.firstIndex(where: { $0.id == id }) { change(&needs![i]) } }
    func drop(need id: UUID) { needs?.removeAll { $0.id == id } }

    // MARK: Pages

    func loadPage(of person: UUID) async throws {
        guard let home else { return }
        pages[person] = try await home.extras(of: person) ?? ProfileExtras()
    }
    func change(page person: UUID, _ change: (inout ProfileExtras) -> Void) { change(&pages[person, default: ProfileExtras()]) }
}

/// Typing straight into the page, as large as the words leave room for. Return doesn't start a new line.
struct BigTyping: View {
    let label: String
    @Binding var text: String
    let limit: Int
    var largest: CGFloat = 40
    var done: () -> Void = {}
    @FocusState private var focused: Bool

    private var size: CGFloat { text.count < 32 ? largest : text.count < 80 ? largest * 0.75 : largest * 0.5 }

    var body: some View {
        TextField("", text: $text, prompt: Text(label).foregroundStyle(Color.soft), axis: .vertical)
            .font(.pitBold(size)).tracking(-0.025 * size).tint(Color.mark)
            .focused($focused)
            .submitLabel(.done)
            .onChange(of: text) { _, new in
                let clean = new.replacingOccurrences(of: "\n", with: "")
                if clean.count > limit { text = String(clean.prefix(limit)) } else if clean != new { text = clean; done() }
            }
            .accessibilityLabel(label)
            .onAppear { focused = true }
    }
}

/// A page for writing one thing: a few thin words, then the trader's own.
struct SayPage<Panel: View>: View {
    let left: String
    let lead: String
    let prompt: String
    @Binding var text: String
    let limit: Int
    var note: String?
    var back: (() -> Void)?
    let cancel: () -> Void
    @ViewBuilder var panel: Panel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if let back { Button("Back", action: back).buttonStyle(Reach()) } else { Text(left) }
                Spacer()
                Button("Cancel", action: cancel).buttonStyle(Reach(.trailing))
            }
            .font(.pitLabel(15)).foregroundStyle(Color.soft).frame(minHeight: 44).padding(.horizontal, 24)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Words([.app(lead)], size: 40)
                    BigTyping(label: prompt, text: $text, limit: limit)
                    if let note { Text(note).font(.pitLabel(17)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 14) }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.never)
            Tray { panel }
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper.ignoresSafeArea())
    }
}
