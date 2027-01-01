import SwiftUI

/// Addresses nobody has decided yet. A row appears once its address is filled in, so no button goes nowhere.
enum Links {
    /// Apple needs a privacy policy link inside the app before it can be sold or tested in public.
    static let privacy: URL? = nil
    /// Where a trader can write to ThePit, such as a mailto link.
    static let contact: URL? = nil
}

/// ThePit's server. Signing in appears once both are filled in, and nothing can be sent before that.
enum Home {
    static let address: URL? = nil
    /// The publishable key, which the website already shows to everyone. Never the secret one.
    static let key = ""
    static var server: Server? { address.map { Server(address: $0, key: key) } }
}

struct SettingsView: View {
    @Environment(Pit.self) private var pit
    @Environment(\.openURL) private var openURL
    @State private var leaving = false

    var body: some View {
        Screen {
            BackBar(to: pit.under) { pit.page = .tabs } trailing: { EmptyView() }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Settings").font(.pitButton(34)).tracking(-1).padding(.horizontal, 24).accessibilityAddTraits(.isHeader)
                    Block {
                        BlockRow(name: "Extra check-in question", value: pit.store.habit?.name ?? "Off") { pit.page = .habit }
                        Hair()
                        BlockRow(name: "News and sessions") { pit.page = .market }
                        if !pit.sync.website.rules.isEmpty { Hair(); BlockRow(name: "My rules", value: "\(pit.sync.website.rules.count)") { pit.page = .pinned } }
                    }
                    Block {
                        if pit.sync.server != nil {
                            AccountRow()
                            Hair()
                            BlockRow(name: "Pit Boss", value: pit.boss.hasAgreed ? "On" : "Off") { pit.page = .bossSettings }
                            Hair()
                        }
                        BlockRow(name: "My data", value: pit.sync.isOn ? "Here and in my account" : "On this iPhone") { pit.page = .about }
                    }
                    if pit.floor.home?.isOpen == true {
                        Block { BlockRow(name: "People I blocked") { pit.page = .blocked } }
                    } else {
                        // With an account these two are on my page.
                        Block { WhyAndBadgesRows() }
                    }
                    Block {
                        BlockRow(name: "Learn to journal", symbol: .learn) { pit.page = .learn }
                        if pit.floor.home != nil {
                            Hair()
                            BlockRow(name: "Ask for a feature", symbol: .idea) { pit.openCommunityNeeds() }
                        }
                    }
                    if Links.privacy != nil || Links.contact != nil || pit.sync.isOn {
                        Block {
                            if let privacy = Links.privacy { BlockRow(name: "Privacy") { openURL(privacy) }; Hair() }
                            if let contact = Links.contact { BlockRow(name: "Get help") { openURL(contact) }; Hair() }
                            if pit.sync.isOn { signOut }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {}
    }

    /// No chevron, because it does something instead of opening something.
    private var signOut: some View {
        Button {
            guard !leaving else { return }
            leaving = true
            Task { await pit.sync.signOut(); leaving = false }
        } label: { BlockRow(name: "Sign out") }
            .buttonStyle(Pressed())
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
                    Words(habit == nil ? [.app("When I check in, I’m asked about trading and"), .mine("nothing else.")]
                          : [.app("When I check in, I’m also asked about"), .mine((habit?.name.lowercased() ?? "") + ".")], size: 56)
                    Words([.app("It’s one question with three answers: I already went, I’m going after, not today. There’s no score.")], size: 25)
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
        return Button { pit.store.habit = habit } label: {
            HStack {
                Text(label).font(chosen ? .pitBold(36) : .custom(PitFont.regular, fixedSize: 36)).tracking(-1)
                Spacer()
                if chosen { Image(systemName: "checkmark").font(.system(size: 22, weight: .bold)).accessibilityHidden(true) }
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
        Lesson(who: "PB Trading", what: "What to write before, during and after a trade.", kind: "19 minute video", id: "https://www.youtube.com/watch?v=V9TZfY2Okn0"),
        Lesson(who: "Brett Steenbarger", what: "Five ways journals go wrong.", kind: "Article", id: "https://traderfeed.blogspot.com/2019/05/trading-psychology-techniques-1-keeping.html"),
        Lesson(who: "Jared Tendler", what: "Three questions for a blank page.", kind: "Article", id: "https://jaredtendler.com/effective-journaling"),
        Lesson(who: "ICT", what: "Marking up a Nasdaq chart, from the month down.", kind: "Video", id: "https://www.youtube.com/watch?v=FQqwmDJOtxk"),
        Lesson(who: "ICT", what: "Write every day, even with no trade.", kind: "58 minute video", id: "https://www.youtube.com/watch?v=QSqIeu9tjek"),
        Lesson(who: "Brett Steenbarger", what: "Plan for being wrong first.", kind: "Short video", id: "https://www.youtube.com/watch?v=Zac73JRW4oI"),
        Lesson(who: "Brett Steenbarger", what: "Turn a grade into tomorrow’s plan.", kind: "Webinar", id: "https://www.youtube.com/watch?v=nW5EfXCkqKI"),
    ]

    var body: some View {
        Screen {
            TopBar(left: "Learn to journal") { Button("Done") { pit.page = .settings }.buttonStyle(Reach(.trailing)) }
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
                    Text("These open outside the app. \(Bundle.main.appName) isn’t connected to any of these people.").font(.pitLabel(16)).padding(.top, 12)
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {}
    }
}
