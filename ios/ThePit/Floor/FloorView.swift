import SwiftUI

/// The Floor: the feed and the chats, with pages that open on top so the trader's place in the feed is kept.
struct FloorView: View {
    /// Opens on the chats, for a tab of their own.
    var chats = false
    @Environment(Pit.self) private var pit
    @State private var signingIn = false

    var body: some View {
        let floor = pit.floor
        Group {
            if floor.service?.isOpen != true {
                if signingIn {
                    SignInView(to: chats ? "Chats" : "Floor") { signingIn = false }
                } else {
                    Door { signingIn = true }
                }
            } else if let me = floor.me {
                if me.signed < Floor.rules { RulesPage() } else { pages }
            } else {
                Waiting()
            }
        }
        .overlay(alignment: .top) { Trouble() }
        .task(id: floor.service?.isOpen) { await floor.enter() }
    }

    private var pages: some View {
        let path = pit.floor.path
        return ZStack {
            GeometryReader { screen in Group { if chats { ChatsPage() } else { FeedPage() } }.fitted(to: screen.size) }
                .accessibilityHidden(!path.isEmpty).allowsHitTesting(path.isEmpty)
            FloorStops(path: path)
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper.ignoresSafeArea())
    }
}

/// Something didn't work. It comes down from the top, says so, and goes.
struct Trouble: View {
    @Environment(Pit.self) private var pit
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let problem = pit.floor.problem
        ZStack {
            if let problem {
                Button {
                    pit.floor.problem = nil
                } label: {
                    Text(problem).font(.pitButton(18)).multilineTextAlignment(.leading).frame(
                        maxWidth: .infinity,
                        alignment: .leading
                    )
                    .padding(.horizontal, 24).padding(.vertical, 14)
                    .foregroundStyle(Color.panelInk)
                    .background(Color.panel.ignoresSafeArea(edges: .top))
                    .overlay(alignment: .bottom) { Color.paper.frame(height: 1.5) }
                }
                .buttonStyle(Pressed())
                .transition(still ? .opacity : .move(edge: .top))
                .task(id: problem) {
                    AccessibilityNotification.Announcement(problem).post()
                    try? await Task.sleep(for: .seconds(5))
                    if !Task.isCancelled { pit.floor.problem = nil }
                }
            }
        }
        .animation(.settle, value: problem)
    }
}

/// Before signing in.
private struct Door: View {
    let signIn: () -> Void
    var body: some View {
        Screen {
            TopBar(left: "Floor") { EmptyView() }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Words([.app("The Floor is where traders"), .mine("say what really happened.")], size: 60)
                    Words(
                        [
                            .app(
                                "Shared trades, replies, and chats with people I follow. It needs my \(Bundle.main.appName) account, the same one as the website."
                            )
                        ],
                        size: 25
                    )
                    Words(
                        [
                            .app("Signing in also keeps a copy of my journal in that account."),
                            .mine("Nobody on the Floor sees a trade until I share it."),
                        ],
                        size: 25
                    )
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {
            Main(label: "Sign in", action: signIn).padding(.bottom, 8)
            Rule(faint: true)
        }
    }
}

private struct Waiting: View {
    @Environment(Pit.self) private var pit
    var body: some View {
        Screen {
            TopBar(left: "Floor") { EmptyView() }
        } content: {
            if pit.floor.away {
                Words([.app("I can’t reach"), .mine("the Floor"), .app("right now.")], size: 60).padding(.leading, 24)
                    .padding(.trailing, 20)
            }
        } panel: {
            if pit.floor.away {
                Main(label: "Try again") { Task { await pit.floor.enter() } }.padding(.bottom, 8)
                Rule(faint: true)
            }
        }
    }
}

/// Signed once, the same way as the morning check-in.
struct RulesPage: View {
    @Environment(Pit.self) private var pit
    var body: some View {
        HoldPage(
            left: "The Floor",
            phrases: [
                .app("On the Floor I talk about"), .mine("the trade, not the trader."),
                .app("No threats, no hate, no harassment, nothing sexual, no selling."),
                .app("If I do it anyway,"), .mine("it comes down and I’m out."),
            ],
            label: "Hold to sign",
            cancel: { pit.show(.today) }
        ) { Task { await pit.floor.sign() } }
    }
}

/// What someone typed, with their own line breaks.
struct Written: View {
    let text: String
    var size: CGFloat = 23
    var bold = false
    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.35) {
            ForEach(Array(text.split(whereSeparator: \.isNewline).enumerated()), id: \.offset) { _, line in
                Words([bold ? .mine(String(line)) : .app(String(line))], size: size)
            }
        }
    }
}

extension Date {
    /// "9:42 AM" today, "Wed" this week, "Dec 28" before that.
    var onTheFloor: String {
        let now = Clock.now
        if Calendar.current.isDate(self, inSameDayAs: now) { return formatted(date: .omitted, time: .shortened) }
        if now.timeIntervalSince(self) < 6 * 86_400 { return formatted(.dateTime.weekday(.abbreviated)) }
        return formatted(.dateTime.month(.abbreviated).day())
    }
}
