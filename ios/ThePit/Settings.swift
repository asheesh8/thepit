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

    var body: some View {
        Screen {
            TopBar(left: "Settings") { Button("Done") { pit.show(.review) }.frame(minWidth: 44, minHeight: 44, alignment: .trailing) }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(spacing: 0) {
                        row("Add a habit question", pit.store.habit?.name.lowercased() ?? "off") { pit.page = .habit }
                        row("Why I trade", pit.store.why == nil ? "not written" : "") { pit.page = .why }
                        row("My badges", "\(Badge.all(pit.ledger.book).filter(\.isEarned).count) of \(Badge.Kind.allCases.count)") { pit.page = .badges }
                        row("Learn to journal", "") { pit.page = .learn }
                        if pit.sync.server != nil {
                            row("\(Bundle.main.appName) account", pit.sync.isOn ? "on" : pit.sync.trouble == .signedOut ? "signed out" : "off") { pit.page = .sync }
                        }
                        row("My data", pit.sync.isOn ? "here and in my account" : "on this iPhone") { pit.page = .about }
                        if pit.floor.home != nil { row("Ask for a feature", "") { pit.floor.extras.open(from: pit) } }
                        if let privacy = Links.privacy { link("Privacy policy", privacy) }
                        if let contact = Links.contact { link("Write to \(Bundle.main.appName)", contact) }
                        Rule()
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 24)
            }
        } panel: {}
    }

    private func link(_ label: String, _ url: URL) -> some View {
        Link(destination: url) { line(label, "") }
    }

    private func row(_ label: String, _ value: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { line(label, value) }.buttonStyle(Pressed()).accessibilityLabel(value.isEmpty ? label : "\(label), \(value)")
    }

    private func line(_ label: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            Rule()
            HStack(alignment: .firstTextBaseline) {
                Text(label).font(.pitBold(28)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 12)
                Text(value).font(.pitLabel(17))
            }
            .frame(minHeight: 64)
        }
        .contentShape(Rectangle())
    }
}

/// One thing outside trading, asked with the morning check-in. Off until chosen, and only ever one.
struct HabitView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let habit = pit.store.habit
        Screen {
            TopBar(left: "Habit question") { Button("Done") { pit.page = .settings }.frame(minWidth: 44, minHeight: 44, alignment: .trailing) }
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
            TopBar(left: "Learn to journal") { Button("Done") { pit.page = .settings }.frame(minWidth: 44, minHeight: 44, alignment: .trailing) }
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
