import SwiftUI

/// Addresses nobody has decided yet. A row appears once its address is filled in, so no button goes nowhere.
enum Links {
    /// Apple needs a privacy policy link inside the app before it can be sold or tested in public.
    static let privacy: URL? = nil
    /// Where a trader can write to ThePit, such as a mailto link.
    static let contact: URL? = nil
}

/// ThePit's server. Signing in appears once both are filled in, and nothing can be sent before that.
enum ServerSettings {
    static let address: URL? = nil
    /// The publishable key, which the website already shows to everyone. Never the secret one.
    static let key = ""
    static var server: Server? { address.map { Server(address: $0, key: key) } }
}

struct SettingsView: View {
    @Environment(Pit.self) private var pit
    @State private var leaving = false

    var body: some View {
        Screen {
            OpenedTop(title: "Settings", to: pit.under) { pit.page = .tabs }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Block {
                        BlockRow(name: "What can interrupt me", symbol: .notices) {
                            pit.page = .alerts(fromNotices: false)
                        }
                        Hair()
                        BlockRow(name: "Extra check-in question", symbol: .habit) { pit.page = .habit }
                        if !pit.sync.website.rules.isEmpty {
                            Hair()
                            // Moves to My plan once that page is built.
                            BlockRow(name: "My rules", symbol: .plan) { pit.page = .pinned }
                        }
                        if pit.sync.server != nil {
                            Hair()
                            BlockRow(name: "Pit Boss", symbol: .pitBoss) { pit.page = .bossSettings }
                        }
                    }
                    Block {
                        BlockRow(name: "My account and data", symbol: .person) { pit.page = .accountAndData }
                        if Links.privacy != nil || Links.contact != nil {
                            Hair()
                            BlockRow(name: "Privacy and help", symbol: .privacy) { pit.page = .privacyAndHelp }
                        }
                        Hair()
                        BlockRow(name: "News and sessions", symbol: .news) { pit.page = .market }
                        Hair()
                        BlockRow(name: "Learn to journal", symbol: .learn) { pit.page = .learn }
                        if pit.floor.service != nil {
                            Hair()
                            BlockRow(name: "Community Needs", symbol: .idea) { pit.openCommunityNeeds() }
                        }
                    }
                    if pit.sync.isOn {
                        Block { signOut }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
        }
    }

    /// No chevron, because it does something instead of opening something.
    private var signOut: some View {
        Button {
            guard !leaving else { return }
            leaving = true
            Task {
                await pit.sync.signOut()
                leaving = false
            }
        } label: {
            BlockRow(name: "Sign out", symbol: .signOut)
        }
        .buttonStyle(Pressed())
    }
}

/// What is kept about the trader: their ThePit account, and what is on this iPhone.
struct AccountAndDataView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        Screen {
            OpenedTop(title: "My account and data", to: "Settings") { pit.page = .settings }
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    Block {
                        if pit.sync.server != nil {
                            AccountRow()
                            Hair()
                        }
                        BlockRow(name: "My data") { pit.page = .about }
                        if pit.floor.service?.isOpen == true {
                            Hair()
                            BlockRow(name: "People I blocked") { pit.page = .blocked }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
        }
    }
}

/// Links that open outside the app.
struct PrivacyAndHelpView: View {
    @Environment(Pit.self) private var pit
    @Environment(\.openURL) private var openURL

    var body: some View {
        Screen {
            OpenedTop(title: "Privacy and help", to: "Settings") { pit.page = .settings }
        } content: {
            ScrollView {
                Block {
                    if let privacy = Links.privacy {
                        BlockRow(name: "Privacy") { openURL(privacy) }
                    }
                    if Links.privacy != nil, Links.contact != nil { Hair() }
                    if let contact = Links.contact {
                        BlockRow(name: "Get help") { openURL(contact) }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
        }
    }
}

/// One thing outside trading, asked with the morning check-in. Off until chosen, and only ever one.
struct HabitView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let habit = pit.store.habit
        Screen {
            TopBar(left: "Habit question") { Button("Done") { pit.page = .settings }.buttonStyle(Reach(.trailing)) }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Words(
                        habit == nil
                            ? [.app("When I check in, I’m asked about trading and"), .mine("nothing else.")]
                            : [
                                .app("When I check in, I’m also asked about"),
                                .mine((habit?.name.lowercased() ?? "") + "."),
                            ],
                        size: 56
                    )
                    Words(
                        [
                            .app(
                                "It’s one question with three answers: I already went, I’m going after, not today. There’s no score."
                            )
                        ],
                        size: 25
                    )
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {
            option("Nothing else", nil)
            ForEach(Habit.allCases, id: \.self) { option($0.name, $0) }
            Rule(faint: true).padding(.top, 8)
        }
    }

    private func option(_ label: String, _ habit: Habit?) -> some View {
        let chosen = pit.store.habit == habit
        return Button {
            pit.store.habit = habit
        } label: {
            HStack {
                Text(label).font(chosen ? .pitBold(36) : .custom(PitFont.regular, fixedSize: 36)).tracking(-1)
                Spacer()
                if chosen {
                    Image(systemName: "checkmark").font(.system(size: 22, weight: .bold)).accessibilityHidden(true)
                }
            }
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityLabel(label)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// People who teach journaling well, and what each one is good for.
struct LearnView: View {
    @Environment(Pit.self) private var pit

    private struct Lesson: Identifiable { let who: String, what: String, kind: String, id: String }
    private let lessons = [
        Lesson(
            who: "PB Trading",
            what: "What to write before, during and after a trade.",
            kind: "19 minute video",
            id: "https://www.youtube.com/watch?v=V9TZfY2Okn0"
        ),
        Lesson(
            who: "Brett Steenbarger",
            what: "Five ways journals go wrong.",
            kind: "Article",
            id: "https://traderfeed.blogspot.com/2019/05/trading-psychology-techniques-1-keeping.html"
        ),
        Lesson(
            who: "Jared Tendler",
            what: "Three questions for a blank page.",
            kind: "Article",
            id: "https://jaredtendler.com/effective-journaling"
        ),
        Lesson(
            who: "ICT",
            what: "Marking up a Nasdaq chart, from the month down.",
            kind: "Video",
            id: "https://www.youtube.com/watch?v=FQqwmDJOtxk"
        ),
        Lesson(
            who: "ICT",
            what: "Write every day, even with no trade.",
            kind: "58 minute video",
            id: "https://www.youtube.com/watch?v=QSqIeu9tjek"
        ),
        Lesson(
            who: "Brett Steenbarger",
            what: "Plan for being wrong first.",
            kind: "Short video",
            id: "https://www.youtube.com/watch?v=Zac73JRW4oI"
        ),
        Lesson(
            who: "Brett Steenbarger",
            what: "Turn a grade into tomorrow’s plan.",
            kind: "Webinar",
            id: "https://www.youtube.com/watch?v=nW5EfXCkqKI"
        ),
    ]

    var body: some View {
        Screen {
            TopBar(left: "Learn to journal") {
                Button("Done") { pit.page = pit.waysBack.fromLearn }.buttonStyle(Reach(.trailing))
            }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Words([.app("Start with"), .mine("one line a day.")], size: 62).padding(.bottom, 22)
                    ForEach(lessons) { lesson in
                        Link(destination: URL(string: lesson.id)!) {
                            VStack(alignment: .leading, spacing: 8) {
                                Rule()
                                Words([.mine(lesson.what)], size: 28)
                                Text("\(lesson.who). \(lesson.kind).").font(.pitLabel(16))
                            }
                            .padding(.bottom, 16)
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel("\(lesson.what) \(lesson.who). \(lesson.kind).")
                        .accessibilityHint("Opens outside the app")
                    }
                    Rule()
                    Text("These open outside the app. \(Bundle.main.appName) isn’t connected to any of these people.")
                        .font(.pitLabel(16)).padding(.top, 12)
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {
        }
    }
}
