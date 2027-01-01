import SwiftUI

/// What a person's page says beyond trades: why they do it, and one row that opens their list. Nothing when both are empty.
struct PersonExtras: View {
    let person: FloorPerson
    @Environment(Pit.self) private var pit

    var body: some View {
        let extras = pit.floor.extras.pages[person.id] ?? ProfileExtras(), mine = person.id == pit.floor.me?.id
        VStack(alignment: .leading, spacing: 12) {
            if !person.blocked {
                if !extras.why.isEmpty { Words([.app(mine ? "I do this" : "\(person.name) does this"), .mine(extras.why.ended)], size: 20) }
                if !extras.links.isEmpty {
                    BoxRow(label: "What shaped \(mine ? "me" : person.name)", value: extras.links.count.of("link")) { pit.floor.open(.shelf(person.id, name: person.name)) }
                }
            }
        }
        .task(id: person.id) { try? await pit.floor.extras.loadPage(of: person.id) }
    }
}

/// A row that opens something, on a page that is otherwise words.
private struct BoxRow: View {
    let label: String
    let value: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                Text(label).font(.pitButton(17)).multilineTextAlignment(.leading)
                Spacer(minLength: 12)
                Text(value).font(.pitLabel(15)).foregroundStyle(Color.soft)
            }
            .padding(.horizontal, 14).frame(minHeight: 50).background(Color.card)
            .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1).accessibilityHidden(true) }
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
    }
}

/// The trader's own badges, as one row on their page.
struct MyBadges: View {
    @Environment(Pit.self) private var pit
    var body: some View {
        let earned = Badge.all(pit.ledger.book).filter(\.isEarned).count
        BoxRow(label: "My badges", value: "\(earned) of \(Badge.Kind.allCases.count)") { pit.page = .badges }
    }
}

/// Two more things to change about their own page.
struct MyExtraRows: View {
    @Environment(Pit.self) private var pit
    var body: some View {
        Answer(label: "Why I trade", size: 34, height: 54) { pit.page = .why }
        Answer(label: "What shaped me", size: 34, height: 54) { if let me = pit.floor.me { pit.floor.open(.shelf(me.id, name: me.name)) } }
    }
}

/// Videos, books and pages that shaped how somebody trades.
struct ShelfPage: View {
    let id: UUID
    let name: String
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @Environment(\.openURL) private var openURL

    var body: some View {
        let links = pit.floor.extras.pages[id]?.links, mine = id == pit.floor.me?.id
        VStack(spacing: 0) {
            FloorTop()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Words(headline(mine, empty: links?.isEmpty ?? false), size: 40).padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
                    if let links, !links.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(links) { row($0, mine) }
                            Text("These open outside the app.").font(.pitLabel(15)).foregroundStyle(Color.soft).padding(.horizontal, 24)
                        }
                        .padding(.vertical, 12).background(Color.ground)
                    }
                }
            }
            .modifier(Settles())
            FloorTray {
                if mine {
                    Shout(label: "Add something", size: 28) { pit.floor.open(.addLink) }
                }
                Rule(faint: true)
            }
        }
        .task(id: pit.floor.path.last?.page) { if pit.floor.path.last?.page == .shelf(id, name: name) { await pit.floor.attempt { try await pit.floor.extras.loadPage(of: id) } } }
    }

    private func headline(_ mine: Bool, empty: Bool) -> [Phrase] {
        if empty { return mine ? [.app("What shaped how I trade?"), .mine("A video, a book, a teacher.")] : [.mine(name), .app("hasn’t listed anything yet.")] }
        return mine ? [.app("This shaped"), .mine("how I trade.")] : [.app("This shaped how"), .mine(name), .app("trades.")]
    }

    private func row(_ link: ShelfLink, _ mine: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(link.category.tag).accessibilityHidden(true)
                Spacer(minLength: 12)
                Button(mine ? "Take it off" : "Report") { if mine { remove(link) } else { pit.floor.open(.report(Reported(.resource, link.id, by: id, name: name))) } }
                    .buttonStyle(Reach(.trailing)).accessibilityLabel(mine ? "Take off \(link.title)" : "Report \(link.title)")
            }
            .font(.pitLabel(14)).foregroundStyle(Color.soft).padding(.horizontal, 14)
            Button { if let address = link.address { openURL(address) } } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(link.title).font(.pitButton(21)).tracking(-0.4).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Text(link.place).font(.pitLabel(15)).foregroundStyle(Color.soft).lineLimit(1).truncationMode(.middle)
                }
                .padding(.horizontal, 14).padding(.bottom, 14).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            .accessibilityLabel("\(link.title). \(link.category.tag) on \(link.place)").accessibilityAddTraits(.isLink).accessibilityHint("Opens outside the app")
        }
        .foregroundStyle(Color.ink)
        .background(Color.card)
        .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1).allowsHitTesting(false).accessibilityHidden(true) }
        .padding(.horizontal, 12)
    }

    private func remove(_ link: ShelfLink) {
        guard let home = pit.floor.extras.home else { return }
        Task { if await pit.floor.attempt({ try await home.remove(link: link.id) }) { withAnimation(.settle) { pit.floor.extras.change(page: id) { $0.links.removeAll { $0.id == link.id } } } } }
    }
}

/// A link, a name for it, and what it is.
struct AddLinkPage: View {
    private enum Step { case address, title, category }
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var step = Step.address
    @State private var address = ""
    @State private var title = ""
    @State private var working = false

    private var place: String { ShelfLink(id: UUID(), title: "", url: address.trimmed).place }

    var body: some View {
        Group {
            switch step {
            case .address:
                SayPage(left: "What shaped me", lead: "It’s at", prompt: "youtube.com/…", text: $address, limit: 500, cancel: leave) {
                    Main(label: "Next") { step = .title }.disabled(ShelfLink.address(address) == nil).padding(.bottom, 12)
                }
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
            case .title:
                SayPage(left: "What shaped me", lead: "It’s called", prompt: "the 2022 mentorship", text: $title, limit: ShelfLink.longestTitle, back: { step = .address }, cancel: leave) {
                    Main(label: "Next") { step = .category }.disabled(title.trimmed.isEmpty).padding(.bottom, 12)
                }
            case .category:
                Asking(left: "What shaped me", back: { step = .title }, cancel: leave, phrases: [.mine(title.trimmed), .app("on \(place) is"), .blank], largest: 44) {
                    Tray { ForEach(ShelfLink.Category.allCases, id: \.self) { category in Answer(label: category.label, size: 34, height: 56) { add(category) } } }.disabled(working)
                }
            }
        }
        .modifier(Settles(by: 0))
    }

    private func add(_ category: ShelfLink.Category) {
        guard let home = pit.floor.extras.home, let me = pit.floor.me?.id, let url = ShelfLink.address(address), !working else { return }
        working = true
        let last = pit.floor.extras.pages[me]?.links.count ?? 0
        Task {
            if await pit.floor.attempt({ try await home.add(link: title.trimmed, url, category, place: last); try await pit.floor.extras.loadPage(of: me) }) { leave() }
            working = false
        }
    }
}
