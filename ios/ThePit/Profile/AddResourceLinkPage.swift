import SwiftUI

/// Adding something that shaped them: where it is, what it is called, and what kind it is.
struct AddResourceLinkPage: View {
    private enum Step { case address, title, category }

    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var step = Step.address
    @State private var address = ""
    @State private var title = ""
    @State private var isSending = false

    private let name = "What shaped me"

    var body: some View {
        Group {
            switch step {
            case .address: addressPage
            case .title: titlePage
            case .category: categoryPage
            }
        }
        .modifier(Settles(by: 0))
    }

    private var addressPage: some View {
        WritingPage(
            name: name,
            opening: "It’s at",
            example: "youtube.com/…",
            text: $address,
            limit: ResourceLink.longestAddress,
            cancel: leave
        ) {
            Main(label: "Next") { step = .title }
                .disabled(ResourceLink.webAddress(from: address) == nil)
                .padding(.bottom, 12)
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .keyboardType(.URL)
    }

    private var titlePage: some View {
        WritingPage(
            name: name,
            opening: "It’s called",
            example: "the mentorship",
            text: $title,
            limit: ResourceLink.longestTitle,
            back: { step = .address },
            cancel: leave
        ) {
            Main(label: "Next") { step = .category }
                .disabled(title.trimmed.isEmpty)
                .padding(.bottom, 12)
        }
    }

    private var categoryPage: some View {
        let siteName = ResourceLink.siteName(of: address)
        return Asking(
            left: name,
            back: { step = .title },
            cancel: leave,
            phrases: [.mine(title.trimmed), .app("on \(siteName) is"), .blank],
            largest: 44
        ) {
            Tray {
                ForEach(ResourceLink.Category.allCases, id: \.self) { category in
                    Answer(label: category.answer, size: 34, height: 56) { add(as: category) }
                }
            }
            .disabled(isSending)
        }
    }

    private func add(as category: ResourceLink.Category) {
        guard !isSending, let me = pit.floor.me?.id, let url = ResourceLink.webAddress(from: address) else { return }
        isSending = true
        Task {
            let worked = await pit.floor.attempt {
                try await pit.floor.profileDetails.addLink(title.trimmed, to: url, as: category, onPageOf: me)
            }
            isSending = false
            if worked { leave() }
        }
    }
}
