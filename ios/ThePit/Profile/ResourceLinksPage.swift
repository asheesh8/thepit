import SwiftUI

/// Why somebody trades, and the videos, books and pages that shaped how. My own why has a page to itself.
struct ResourceLinksPage: View {
    let person: UUID
    let name: String
    @Environment(Pit.self) private var pit

    private var isMine: Bool { person == pit.floor.me?.id }
    /// Nil until they arrive.
    private var details: ProfileDetails? { pit.floor.profileDetails.details(of: person) }

    private var hasLinks: Bool { details?.links.isEmpty == false }

    var body: some View {
        VStack(spacing: 0) {
            FloorBar()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Words(headline, size: 40)
                        .padding(.leading, 24).padding(.trailing, 20).padding(.vertical, 20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.paper)
                    if let links = details?.links, !links.isEmpty { list(links) }
                }
            }
            .modifier(Settles())
            // The gray behind the links goes on to the bottom of the page, however few there are.
            .background(hasLinks ? Color.ground : .paper)
            if isMine {
                FloorTray {
                    BottomAction(label: "Add something") { pit.floor.open(.addResourceLink) }
                    Color.panelLine.frame(height: 1)
                }
            } else {
                FloorTray(room: TrayRoom.tabsAlone) {}
            }
        }
        .task(id: pit.floor.path.last?.page) {
            guard pit.floor.path.last?.page == .resourceLinks(of: person, name: name) else { return }
            await pit.floor.attempt { try await pit.floor.profileDetails.load(person) }
        }
    }

    private var headline: [Phrase] {
        if let why = details?.why, !why.isEmpty, !isMine {
            // In their own voice, because what they wrote can say "my".
            return [.mine("\(name):"), .app("I do this"), .mine(why.ended)]
        }
        let isEmpty = details?.links.isEmpty ?? false
        switch (isMine, isEmpty) {
        case (true, true): return [.app("What shaped how I trade?"), .mine("A video, a book, a teacher.")]
        case (true, false): return [.app("This shaped"), .mine("how I trade.")]
        case (false, true): return [.mine(name), .app("hasn’t listed anything yet.")]
        case (false, false): return [.app("This shaped how"), .mine(name), .app("trades.")]
        }
    }

    private func list(_ links: [ResourceLink]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if details?.why.isEmpty == false, !isMine {
                BlockTitle(title: "What shaped \(name)")
            }
            ForEach(links) { link in
                LinkBlock(link: link, actionName: isMine ? "Take it off" : "Report") {
                    if isMine { remove(link) } else { report(link) }
                }
            }
            Text("These open outside the app.")
                .font(.pitLabel(15)).foregroundStyle(Color.soft)
                .padding(.horizontal, 24)
        }
        .padding(.vertical, 12)
    }

    private func report(_ link: ResourceLink) {
        pit.floor.open(.report(Reported(.resource, link.id, by: person, name: name)))
    }

    private func remove(_ link: ResourceLink) {
        Task {
            await pit.floor.attempt {
                try await pit.floor.profileDetails.removeLink(link.id, fromPageOf: person)
            }
        }
    }
}

/// One link: what kind it is, what it is called, and the site it goes to.
private struct LinkBlock: View {
    let link: ResourceLink
    /// "Take it off" on my own list, "Report" on somebody else's.
    let actionName: String
    let action: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        Block {
            HStack {
                Text(link.category.label).accessibilityHidden(true)
                Spacer(minLength: 12)
                Button(actionName, action: action)
                    .buttonStyle(Reach(.trailing))
                    .accessibilityLabel("\(actionName): \(link.title)")
            }
            .font(.pitLabel(14)).foregroundStyle(Color.soft)
            .padding(.horizontal, 14)
            Button(action: open) { words }
                .buttonStyle(Pressed())
                .accessibilityLabel("\(link.title). \(link.category.label) on \(link.siteName)")
                .accessibilityAddTraits(.isLink)
                .accessibilityHint("Opens outside the app")
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(link.title)
                .font(.pitButton(21)).tracking(-0.4)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Text(link.siteName)
                .font(.pitLabel(15)).foregroundStyle(Color.soft)
                .lineLimit(1).truncationMode(.middle)
        }
        .padding(.horizontal, 14).padding(.bottom, 14)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func open() {
        guard let address = link.webAddress else { return }
        openURL(address)
    }
}
