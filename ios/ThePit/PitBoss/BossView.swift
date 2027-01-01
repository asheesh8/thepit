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
            Shout(label: pit.boss.critique(subject) == nil ? "Ask Pit Boss" : "What Pit Boss said", size: 40) { pit.page = .boss(subject) }
            if case .trade = subject { Rule(faint: true) }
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
                BossReply(critique: critique, fresh: arrived, changed: words.spoken != critique.words, done: leave) { again = true } forget: {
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

    private var top: some View {
        TopBar(left: "Pit Boss") { Button("Not now", action: leave).buttonStyle(Reach(.trailing)) }
    }

    private var signedOut: some View {
        Screen { top } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Words([.app("Pit Boss needs"), .mine("my \(Bundle.main.appName) account.")], size: 56)
                    Words([.app("It answers on \(Bundle.main.appName)’s server, so I sign in first. Signing in also keeps a copy of my journal there.")], size: 25)
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {
            Main(label: "Sign in", carries: false) { pit.page = .sync }.padding(.vertical, 8)
            Rule(faint: true)
        }
    }

    /// Once, before anything is sent. Agreeing sends nothing yet: the words come next.
    private var agreeing: some View {
        Screen { top } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Words([.app("Pit Boss is an AI. It"), .mine("tells me straight.")], size: 50)
                    BossTerms()
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {
            Main(label: "I agree, show me the words", carries: false) { pit.motion.cross(); pit.boss.agree() }.padding(.vertical, 8)
            Rule(faint: true)
        }
    }

    private var asking: some View {
        Screen { top } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let trouble { Words([.mine(says(trouble))], size: 30) }
                    Text("This is everything it gets").font(.pitLabel(16)).accessibilityAddTraits(.isHeader)
                    Words(words, size: 25)
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {
            Main(label: reading ? "Reading it" : trouble == .enough ? "Done for today" : "Send these words", carries: false, action: send)
                .disabled(pit.boss.reading != nil || trouble == .enough).padding(.vertical, 8)
            Rule(faint: true)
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

/// Where the words go. Shown before the trader agrees, and kept in Settings.
struct BossTerms: View {
    var body: some View {
        Words([.app("The words go to \(Bundle.main.appName)’s server and on to"), .mine("Claude, an AI made by Anthropic,"), .app("another company. It isn’t told who I am. Anthropic says it deletes them within 30 days, with a few exceptions.")], size: 25)
        Words([.app("My check-in answers about sleep, mood, arguments and being sober or sick"), .mine("are never sent."), .app("Neither are my accounts or chart pictures.")], size: 25)
        Words([.app("What it answers stays on this iPhone. Other traders never see it.")], size: 25)
    }
}

/// What it said, and under a line, what it read.
private struct BossReply: View {
    let critique: PitBoss.Critique
    let fresh: Bool
    let changed: Bool
    let done: () -> Void
    let again: () -> Void
    let forget: () -> Void
    @Environment(Pit.self) private var pit
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var shown = 0
    @State private var forgetting = false

    var body: some View {
        let parts = critique.parts
        GeometryReader { screen in
            VStack(spacing: 0) {
                TopBar(left: "Pit Boss") { Button("Done", action: done).buttonStyle(Reach(.trailing)) }
                ScrollView {
                    VStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 16) {
                            if let parts {
                                Words([.mine(parts.verdict)], size: 50).opacity(shown > 0 ? 1 : 0)
                                ForEach(Array(parts.labeled.enumerated()), id: \.offset) { i, part in
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(part.label).font(.pitButton(16)).accessibilityAddTraits(.isHeader)
                                        Words([.app(part.text)], size: 21)
                                    }
                                    .opacity(shown > i + 1 ? 1 : 0)
                                }
                            } else {
                                // No critique, so no headline and no labels. The trader may need help, so nothing here waits.
                                ForEach(Array(critique.paragraphs.enumerated()), id: \.offset) { _, line in Words([.app(line)], size: 26) }
                                BossHelp()
                            }
                            Text(parts == nil ? "Pit Boss is an AI. Nobody at \(Bundle.main.appName) has read this." : "An AI wrote this from my words alone. It can be wrong, and it isn’t financial advice.").font(.pitLabel(16))
                            if pit.boss.saveFailed { Text("This iPhone is full or locked, so this answer isn’t saved.").font(.pitLabel(16)) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 24).padding(.trailing, 20).padding(.top, 22).padding(.bottom, 26)
                        Rectangle().fill(Color.line).frame(height: 1).padding(.leading, 24).padding(.trailing, 20).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 10) {
                            if parts != nil {
                                Text("What it read").font(.pitLabel(16)).foregroundStyle(Color.soft).accessibilityAddTraits(.isHeader)
                                Words([.app(critique.words)], size: 21)
                            }
                            if changed, parts != nil {
                                Words([.app("I’ve changed this since.")], size: 25).padding(.top, 10)
                                Button(action: again) {
                                    Text("Ask again").font(.pitButton(21)).foregroundStyle(Color.onInk)
                                        .frame(maxWidth: .infinity, minHeight: 58).background(Color.on)
                                }
                                .buttonStyle(Pressed())
                            }
                            Plain(label: "Delete what it said") { forgetting = true }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 24).padding(.trailing, 20).padding(.top, 16).padding(.bottom, 26)
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .fitted(to: screen.size)
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper.ignoresSafeArea())
        .confirmationDialog("Delete what Pit Boss said?", isPresented: $forgetting, titleVisibility: .visible) {
            Button("Delete it", role: .destructive, action: forget)
        }
        .task {
            guard fresh, !still, let parts else { shown = .max; return }
            // The words stay where they are and come up one part at a time.
            for part in 1...(parts.labeled.count + 1) {
                withAnimation(.easeOut(duration: 0.3)) { shown = part }
                try? await Task.sleep(for: .milliseconds(450))
            }
        }
    }
}

/// People to call, under any reply that isn't a critique. Both lines are only in the US.
/// Numbers checked 2027-01-01 at 988lifeline.org and ncpgambling.org. Check them again before launch.
private struct BossHelp: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Free, day and night, in the US").font(.pitLabel(16)).foregroundStyle(Color.soft).accessibilityAddTraits(.isHeader).padding(.bottom, 8)
            Line(name: "988", number: "988", when: "If I’m thinking about hurting myself")
            Line(name: "1-800-MY-RESET", number: "18006973738", when: "If trading has started to feel like gambling")
            Rectangle().fill(Color.line).frame(height: 1).accessibilityHidden(true)
        }
        .padding(.vertical, 6)
    }

    private struct Line: View {
        let name: String, number: String, when: String
        @State private var asking = false
        @Environment(\.openURL) private var open

        var body: some View {
            Button { asking = true } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Call or text \(name)").font(.pitButton(21))
                    Text(when).font(.pitLabel(16))
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading).contentShape(Rectangle())
                .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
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
        Screen {
            TopBar(left: "Pit Boss") { Button("Done") { pit.page = .settings }.buttonStyle(Reach(.trailing)) }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Words(on ? [.app("Pit Boss reads a trade or a day"), .mine("only when I ask.")]
                          : [.app("Pit Boss is"), .mine("off."), .app("I can ask from any trade or closed day, and agree there first.")], size: 50)
                    BossTerms()
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {
            if on {
                Plain(label: "Turn it off and delete its answers") { pit.boss.erase() }
                Rule(faint: true)
            }
        }
    }
}
