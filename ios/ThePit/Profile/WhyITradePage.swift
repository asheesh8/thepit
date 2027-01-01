import SwiftUI

/// Why they do this, in their own words. It stays on the phone until they put it on their page.
struct WhyITradePage: View {
    /// The website has no limit, so a why from there can be longer.
    private static let longestWhy = 120

    @Environment(Pit.self) private var pit
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var isWriting = false
    @State private var text = ""
    @State private var isSending = false

    var body: some View {
        Group {
            if let why = pit.store.why, !isWriting {
                readingPage(why)
            } else {
                GeometryReader { screen in
                    writingPage.fitted(to: screen.size)
                }
            }
        }
        // The Floor says what went wrong on its own pages. This page is outside it.
        .overlay(alignment: .top) { Trouble() }
        .task { await load() }
    }

    // MARK: Parts

    private func readingPage(_ why: String) -> some View {
        Screen {
            BackBar(to: pit.profileWayBackName, back: { pit.leaveProfilePage() }) { EmptyView() }
            TitleBar(title: "Why I trade") { EmptyView() }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Words([.app("I do this"), .mine(why.ended)], size: why.count > 60 ? 34 : 40)
                    Words([.app("I see it each morning, just before I sign."), .app(whoSeesIt)], size: 19)
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {
            buttonLayout {
                PanelButton(label: "Change it") { startWriting(from: why) }
                if let me {
                    pageButton(why, me)
                }
            }
            .padding(.bottom, 10)
            Color.panelLine.frame(height: 1)
        }
    }

    /// Side by side, or one above the other when the largest text would cut their words off.
    private var buttonLayout: AnyLayout {
        textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    }

    private func pageButton(_ why: String, _ me: UUID) -> some View {
        PanelButton(label: isOnMyPage ? "Take it off my page" : "Show it on my page", filled: false) {
            show(isOnMyPage ? "" : why, onPageOf: me)
        }
        .disabled(isSending)
    }

    private var writingPage: some View {
        WritingPage(
            name: "Why I trade",
            opening: "I do this",
            example: "to buy a house",
            text: $text,
            limit: Self.longestWhy,
            note: "I’ll see it each morning, just before I sign.",
            cancel: cancelWriting
        ) {
            HStack(spacing: 20) {
                if pit.store.why != nil {
                    Plain(label: "Delete it", action: delete)
                }
                Main(label: "Keep it", action: keep).disabled(text.trimmed.isEmpty || isSending)
            }
            .padding(.bottom, 12)
        }
    }

    // MARK: What it knows

    /// Nil when nobody is signed in, because then there is no page to put it on.
    private var me: UUID? {
        guard pit.floor.home?.isOpen == true else { return nil }
        return pit.floor.me?.id
    }

    private var whyOnMyPage: String {
        guard let me else { return "" }
        return pit.floor.profileDetails.details(of: me)?.why ?? ""
    }

    private var isOnMyPage: Bool { !whyOnMyPage.isEmpty }
    private var whoSeesIt: String { isOnMyPage ? "It’s on my page too." : "Nobody else sees it." }

    // MARK: What it does

    private func load() async {
        if pit.floor.home?.isOpen == true, pit.floor.me == nil { await pit.floor.enter() }
        guard let me else { return }
        // Without a connection the why on this phone still shows, and nobody asked for the other one.
        try? await pit.floor.profileDetails.load(me)
        // One that was written on the website comes along, unless they are writing a new one right now.
        if pit.store.why == nil, text.isEmpty, isOnMyPage { pit.store.why = whyOnMyPage }
    }

    private func startWriting(from why: String) {
        text = why
        isWriting = true
    }

    private func cancelWriting() {
        if pit.store.why == nil { pit.leaveProfilePage() } else { isWriting = false }
    }

    private func keep() {
        let why = text.trimmed
        pit.store.why = why
        isWriting = false
        // The one on my page is the same one, so it changes too.
        if isOnMyPage, let me { show(why, onPageOf: me) }
    }

    private func delete() {
        pit.store.why = nil
        if isOnMyPage, let me { show("", onPageOf: me) }
        pit.leaveProfilePage()
    }

    private func show(_ why: String, onPageOf me: UUID) {
        guard !isSending else { return }
        isSending = true
        Task {
            await pit.floor.attempt { try await pit.floor.profileDetails.showWhy(why, onPageOf: me) }
            isSending = false
        }
    }
}
