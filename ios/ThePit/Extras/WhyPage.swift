import SwiftUI

/// Why they do this, in their own words. It stays on the phone until they put it on their page.
struct WhyPage: View {
    @Environment(Pit.self) private var pit
    @State private var writing = false
    @State private var text = ""
    @State private var working = false

    /// Someone is signed in, so there is a page to put it on.
    private var me: UUID? { pit.floor.home?.isOpen == true ? pit.floor.me?.id : nil }
    private var shown: Bool { me.flatMap { pit.floor.extras.pages[$0]?.why }.map { !$0.isEmpty } ?? false }

    var body: some View {
        Group {
            if writing || pit.store.why == nil {
                GeometryReader { screen in
                    SayPage(left: "Why I trade", lead: "I do this", prompt: "to buy a house", text: $text, limit: 120, note: "I’ll see it each morning, just before I sign.",
                            cancel: { if pit.store.why == nil { done() } else { writing = false } }) {
                        HStack(spacing: 20) {
                            if pit.store.why != nil { Plain(label: "Delete it") { keep(nil) } }
                            Main(label: "Keep it") { keep(text.trimmed) }.disabled(text.trimmed.isEmpty || working)
                        }
                        .padding(.bottom, 12)
                    }
                    .fitted(to: screen.size)
                }
            } else if let why = pit.store.why {
                Screen {
                    BackBar(to: pit.tab == .floor ? "My page" : "Settings", back: done) { EmptyView() }
                    TitleBar(title: "Why I trade") { EmptyView() }
                } content: {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Words([.app("I do this"), .mine(why.ended)], size: why.count > 60 ? 34 : 40)
                            Words([.app("I see it each morning, just before I sign."), .app(shown ? "It’s on my page too." : "Nobody else sees it.")], size: 19)
                        }
                        .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
                    }
                } panel: {
                    HStack(spacing: 12) {
                        PanelButton(label: "Change it") { text = why; writing = true }
                        if me != nil { PanelButton(label: shown ? "Take it off my page" : "Show it on my page", filled: false) { show(shown ? "" : why) }.disabled(working) }
                    }
                    .padding(.bottom, 10)
                    Color.panelLine.frame(height: 1)
                }
            }
        }
        .overlay(alignment: .top) { Problem() }
        .task { await load() }
    }

    private func done() { pit.page = pit.tab == .floor ? .tabs : .settings }

    /// The website has the same thing, so one written there comes along.
    private func load() async {
        if pit.floor.home?.isOpen == true, pit.floor.me == nil { await pit.floor.enter() }
        guard let me else { return }
        try? await pit.floor.extras.loadPage(of: me)
        if pit.store.why == nil, text.isEmpty, let there = pit.floor.extras.pages[me]?.why, !there.isEmpty { pit.store.why = there }
    }

    private func keep(_ why: String?) {
        let onPage = shown
        pit.store.why = why
        writing = false
        text = ""
        if onPage { show(why ?? "") }
        if why == nil { done() }
    }

    private func show(_ why: String) {
        guard let me, let home = pit.floor.extras.home, !working else { return }
        working = true
        Task {
            if await pit.floor.attempt({ try await home.show(why: why) }) { pit.floor.extras.change(page: me) { $0.why = why } }
            working = false
        }
    }
}

/// The Floor says what went wrong at the top of its own pages. This page is outside it.
private struct Problem: View {
    @Environment(Pit.self) private var pit
    var body: some View {
        if let problem = pit.floor.problem {
            Button { pit.floor.problem = nil } label: {
                Text(problem).font(.pitButton(18)).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24).padding(.vertical, 14).foregroundStyle(Color.panelInk).background(Color.panel.ignoresSafeArea(edges: .top)).overlay(alignment: .bottom) { Hair() }
            }
            .buttonStyle(Pressed())
        }
    }
}

/// One small line over the sentence they are about to sign. Left out when the sentence needs the room.
struct WhyAbove: ViewModifier {
    let phrases: [Phrase]
    let largest: CGFloat
    @Environment(Pit.self) private var pit
    @ScaledMetric(relativeTo: .subheadline) private var room: CGFloat = 50

    func body(content: Content) -> some View {
        if let why = pit.store.why {
            GeometryReader { area in
                let left = CGSize(width: area.size.width, height: area.size.height - room)
                let fits = left.height > 0 && SentenceLayout(phrases, in: left, largest: largest).height <= left.height
                VStack(alignment: .leading, spacing: 0) {
                    if fits {
                        (Text("I do this ").font(.pitLabel(17)) + Text(why.ended).font(.pitButton(17)))
                            .lineLimit(2).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: room, maxHeight: room, alignment: .topLeading)
                            .accessibilityIdentifier("why")
                            .modifier(Arrives(part: .page))
                    }
                    content
                }
            }
        } else {
            content
        }
    }
}
