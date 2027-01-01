import SwiftUI

/// Opens Pit Boss from a trade or a closed day. It isn't there at all until the app has a server to ask.
struct BossButton: View {
    let subject: PitBoss.Subject
    @Environment(Pit.self) private var pit

    private var ready: Bool {
        guard pit.sync.server != nil else { return false }
        if case .day(let day) = subject { return pit.ledger.closing(day) != nil }
        return true
    }

    var body: some View {
        if ready {
            PanelButton(label: pit.boss.critique(subject) == nil ? "Ask Pit Boss" : "What Pit Boss said") { pit.page = .boss(subject) }.padding(.bottom, 8)
        }
    }
}

/// First where the words go, once. Then the words that would go, then what came back.
struct BossView: View {
    let subject: PitBoss.Subject
    @Environment(Pit.self) private var pit
    @State private var trouble: PitBoss.Trouble?
    /// Asking about the same thing again after it changed.
    @State private var again = false
    /// The answer came in while this page was open, so its parts arrive one after another.
    @State private var arrived = false

    private var words: [Phrase] { pit.words(for: subject) }
    private var reading: Bool { pit.boss.reading == subject }

    var body: some View {
        Group {
            if let critique = pit.boss.critique(subject), !again {
                BossReply(critique: critique, about: about, home: home, fresh: arrived, changed: words.spoken != critique.words, done: leave) { again = true } forget: {
                    pit.boss.forget(subject); leave()
                }
            } else if words.isEmpty {
                Color.paper.onAppear(perform: leave)
            } else if !pit.sync.isOn { signedOut } else if pit.boss.agreed { asking } else { agreeing }
        }
        .sensoryFeedback(.impact, trigger: arrived) { _, now in now }
    }

    private func leave() {
        switch subject {
        case .trade(let id): pit.page = .trade(id)
        case .day(let day): pit.page = .day(day)
        }
    }

    private var home: String {
        switch subject {
        case .trade: "Trade"
        case .day(let day): day.name
        }
    }

    private var about: String {
        switch subject {
        case .trade(let id):
            guard let trade = pit.ledger.book.trades.first(where: { $0.id == id }) else { return "Pit Boss" }
            return "Pit Boss on \(trade.result.signedDollars), \(trade.side.rawValue.capitalized) \(trade.market)"
        case .day(let day): return "Pit Boss on \(day.name), \(day.short)"
        }
    }

    private var signedOut: some View {
        BossPage(to: home, back: leave, title: "Pit Boss needs my \(Bundle.main.appName) account.") {
            Block {
                BossText("It answers on \(Bundle.main.appName)’s server, so I sign in first. Signing in also keeps a copy of my journal there.")
            }
        } panel: {
            Main(label: "Sign in", carries: false) { pit.page = .sync }.padding(.bottom, 8)
        }
    }

    /// Once, before anything is sent. Agreeing sends nothing yet: the words come next.
    private var agreeing: some View {
        BossPage(to: home, back: leave, title: "Pit Boss is an AI. It tells me straight.") { BossTerms() } panel: {
            Main(label: "I agree, show me the words", carries: false) { pit.motion.cross(); pit.boss.agree() }.padding(.bottom, 8)
        }
    }

    private var asking: some View {
        BossPage(to: home, back: leave, note: about, title: "This is everything it gets") {
            if let trouble { Block(marked: true) { BossText(says(trouble)) } }
            Block { Words(words, size: 20).padding(14) }
        } panel: {
            Main(label: reading ? "Reading it" : trouble == .enough ? "Done for today" : "Send these words", carries: false, action: send)
                .disabled(pit.boss.reading != nil || trouble == .enough).padding(.bottom, 8)
        }
    }

    private func send() {
        trouble = nil
        let words = words.spoken
        Task {
            trouble = await pit.boss.ask(subject, words: words)
            if trouble == nil, pit.boss.critique(subject)?.words == words { arrived = true; again = false }
        }
    }

    private func says(_ trouble: PitBoss.Trouble) -> String {
        switch trouble {
        case .signedOut: "I’m signed out, so nothing was read."
        case .offline: "No answer came back. I can try again when there’s a connection."
        case .enough: "Pit Boss is done for today. I can ask again tomorrow."
        case .broken: "Pit Boss can’t answer right now. I can try again later."
        }
    }
}

/// A page opened from a trade or a day: back at the top, what it is on paper, then blocks.
private struct BossPage<Trailing: View, Content: View, Panel: View>: View {
    let to: String
    let back: () -> Void
    var note = ""
    /// None when there is nothing to put in a headline.
    var title: String?
    var titleShown = true
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content
    @ViewBuilder var panel: Panel

    var body: some View {
        Screen { BackBar(to: to, back: back) { trailing } } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let title {
                        VStack(alignment: .leading, spacing: 6) {
                            if !note.isEmpty { Text(note).font(.pitLabel(15)).foregroundStyle(Color.soft) }
                            Text(title).font(.pitBold(34)).tracking(-1).fixedSize(horizontal: false, vertical: true)
                                .opacity(titleShown ? 1 : 0).accessibilityAddTraits(.isHeader)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24).padding(.top, 4).padding(.bottom, 16)
                        .background(Color.paper)
                    }
                    Hair()
                    VStack(alignment: .leading, spacing: 12) { content }.padding(.vertical, 12)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.ground)
        } panel: { panel }
    }
}

extension BossPage where Trailing == EmptyView {
    init(to: String, back: @escaping () -> Void, note: String = "", title: String?, @ViewBuilder content: () -> Content, @ViewBuilder panel: () -> Panel) {
        self.init(to: to, back: back, note: note, title: title, trailing: { EmptyView() }, content: content, panel: panel)
    }
}

/// Words in a block, with a bold label over them when they need one.
private struct BossText: View {
    var label: String?
    let text: String
    init(_ text: String, label: String? = nil) { self.text = text; self.label = label }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let label { Text(label).font(.pitButton(15)).accessibilityAddTraits(.isHeader) }
            Text(text).font(.custom(PitFont.regular, size: 18, relativeTo: .body)).lineSpacing(4)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
    }
}

/// Small print under a block.
private struct BossNote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.pitLabel(15)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 26)
    }
}

/// Where the words go. Shown before the trader agrees, and kept in Settings.
struct BossTerms: View {
    var body: some View {
        Block {
            BossText("The words go to \(Bundle.main.appName)’s server and on to Claude, an AI made by Anthropic, another company. It isn’t told who I am. Anthropic says it deletes them within 30 days, with a few exceptions.", label: "Who gets my words")
            Hair()
            BossText("My check-in answers about sleep, mood, arguments and being sober or sick. My accounts and chart pictures.", label: "What is never sent")
            Hair()
            BossText("What it answers stays on this iPhone. Other traders never see it.", label: "Who sees the answer")
        }
    }
}

/// What it said. What it read is one tap away.
private struct BossReply: View {
    let critique: PitBoss.Critique
    let about: String
    let home: String
    let fresh: Bool
    let changed: Bool
    let done: () -> Void
    let again: () -> Void
    let forget: () -> Void
    @Environment(Pit.self) private var pit
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var shown = 0
    @State private var forgetting = false
    @State private var source = false

    var body: some View {
        // A stack rather than a group, so looking at what it read doesn't start the answer over.
        ZStack {
            if source {
                BossPage(to: "Pit Boss", back: { pit.motion.cross(); source = false }, title: "What it read") {
                    Block { BossText(critique.words) }
                } panel: { EmptyView() }
            } else if let parts = critique.parts { said(parts) } else { help }
        }
        .confirmationDialog("Delete what Pit Boss said?", isPresented: $forgetting, titleVisibility: .visible) {
            Button("Delete it", role: .destructive, action: forget)
        }
        .task {
            guard fresh, !still, let parts = critique.parts else { shown = .max; return }
            // The words stay where they are and come up one part at a time.
            for part in 1...(parts.labeled.count + 1) {
                withAnimation(.easeOut(duration: 0.3)) { shown = part }
                try? await Task.sleep(for: .milliseconds(450))
            }
        }
    }

    private func said(_ parts: PitBoss.Parts) -> some View {
        BossPage(to: home, back: done, note: about, title: parts.verdict, titleShown: shown > 0) {
            Button("What it read") { pit.motion.cross(); source = true }.buttonStyle(Reach(.trailing))
        } content: {
            Block {
                ForEach(Array(parts.labeled.enumerated()), id: \.offset) { i, part in
                    if i > 0 { Hair() }
                    BossText(part.text, label: part.label).opacity(shown > i + 1 ? 1 : 0)
                }
            }
            if changed { BossNote("I’ve changed this since.") }
            BossNote("An AI wrote this from my words alone. It can be wrong, and it isn’t financial advice. Other traders can’t see it.")
            unsaved
        } panel: {
            HStack(spacing: 10) {
                if changed { PanelButton(label: "Ask again", action: again) }
                PanelButton(label: "Delete it", filled: false) { forgetting = true }
            }
            .padding(.bottom, 8)
        }
    }

    /// No critique, so no headline and no labels. The trader may need help, so nothing here waits.
    private var help: some View {
        BossPage(to: home, back: done, title: nil) {
            Block { BossText(critique.paragraphs.joined(separator: "\n\n")) }
            BossHelp()
            BossNote("Pit Boss is an AI. Nobody at \(Bundle.main.appName) has read this.")
            unsaved
        } panel: {
            PanelButton(label: "Delete it", filled: false) { forgetting = true }.padding(.bottom, 8)
        }
    }

    @ViewBuilder private var unsaved: some View {
        if pit.boss.saveFailed { BossNote("This iPhone is full or locked, so this answer isn’t saved.") }
    }
}

/// People to call, under any reply that isn't a critique. Both lines are only in the US.
/// Numbers checked 2027-01-01 at 988lifeline.org and ncpgambling.org. Check them again before launch.
private struct BossHelp: View {
    var body: some View {
        BlockTitle(title: "Free, day and night, in the US")
        Block {
            Line(name: "988", number: "988", when: "If I’m thinking about hurting myself")
            Hair()
            Line(name: "1-800-MY-RESET", number: "18006973738", when: "If trading has started to feel like gambling")
        }
    }

    private struct Line: View {
        let name: String, number: String, when: String
        @State private var asking = false
        @Environment(\.openURL) private var open

        var body: some View {
            Button { asking = true } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Call or text \(name)").font(.pitButton(19))
                        Text(when).font(.pitLabel(15)).foregroundStyle(Color.soft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14).frame(minHeight: 64).contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            .confirmationDialog(name, isPresented: $asking, titleVisibility: .visible) {
                Button("Call") { open(URL(string: "tel:\(number)")!) }
                Button("Text") { open(URL(string: "sms:\(number)")!) }
            }
        }
    }
}

/// Settings: what it is, where words go, and the way out.
struct BossSettings: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let on = pit.boss.agreed
        BossPage(to: "Settings", back: { pit.page = .settings }, title: on ? "Pit Boss reads only when I ask." : "Pit Boss is off.") {
            if !on { Block { BossText("I can ask from any trade or closed day, and agree there first.") } }
            BossTerms()
        } panel: {
            if on { PanelButton(label: "Turn it off and delete its answers", filled: false) { pit.boss.erase() }.padding(.bottom, 8) }
        }
    }
}
