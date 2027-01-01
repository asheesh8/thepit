import SwiftUI

/// Opens Pit Boss from a trade or a closed day. It isn't there at all until the app has a server to ask.
struct BossButton: View {
    let subject: PitBoss.Subject
    @Environment(Pit.self) private var pit

    private var canAsk: Bool {
        guard pit.sync.server != nil else { return false }
        switch subject {
        case .trade: return true
        case .day(let day): return pit.ledger.closing(day) != nil
        }
    }

    private var label: String {
        pit.boss.critique(of: subject) == nil ? "Ask Pit Boss" : "What Pit Boss said"
    }

    var body: some View {
        if canAsk {
            PanelButton(label: label, symbol: .pitBoss) { pit.page = .boss(subject) }.padding(.bottom, 8)
        }
    }
}

/// First where the words go, once. Then the words that would go, then what came back.
struct BossView: View {
    let subject: PitBoss.Subject

    @Environment(Pit.self) private var pit
    @State private var trouble: PitBoss.Trouble?
    /// The trader wants a new answer, because the trade or day changed.
    @State private var isAskingAgain = false
    /// The answer came in while this page was open.
    @State private var hasNewAnswer = false

    private var words: [Phrase] { pit.wordsForPitBoss(about: subject) }

    var body: some View {
        Group {
            if let critique = pit.boss.critique(of: subject), !isAskingAgain {
                reply(critique)
            } else if words.isEmpty {
                // The trade was deleted, so there is nothing to ask about.
                Color.paper.onAppear(perform: goBack)
            } else if !pit.sync.isOn {
                signInPage
            } else if !pit.boss.hasAgreed {
                agreePage
            } else {
                sendPage
            }
        }
        .sensoryFeedback(.impact, trigger: hasNewAnswer) { _, isNew in isNew }
    }

    // MARK: Pages

    private func reply(_ critique: PitBoss.Critique) -> some View {
        BossReply(
            critique: critique,
            backTo: backTo,
            isNew: hasNewAnswer,
            changedNote: changedNote(since: critique),
            back: goBack,
            askAgain: { isAskingAgain = true },
            forget: {
                pit.boss.forget(subject)
                goBack()
            }
        )
    }

    private var signInPage: some View {
        let appName = Bundle.main.appName
        return BossPage(to: backTo, back: goBack, title: "Pit Boss needs my \(appName) account.") {
            Block {
                BossText(
                    "It answers on \(appName)’s server, so I sign in first. "
                        + "Signing in also keeps a copy of my journal there."
                )
            }
        } panel: {
            Main(label: "Sign in", carries: false) { pit.page = .sync }.padding(.bottom, 8)
        }
    }

    /// Agreeing sends nothing yet: the words come next.
    private var agreePage: some View {
        BossPage(to: backTo, back: goBack, title: "Pit Boss is an AI. It tells me straight.") {
            BossTerms()
        } panel: {
            Main(label: "I agree, show me the words", carries: false) {
                pit.motion.cross()
                pit.boss.agree()
            }
            .padding(.bottom, 8)
        }
    }

    private var sendPage: some View {
        BossPage(to: backTo, back: goBack, note: about, title: "This is everything it gets") {
            if let trouble {
                Block(marked: true) { BossText(explanation(of: trouble)) }
            }
            Block { Words(words, size: 20).padding(14) }
        } panel: {
            Main(label: sendLabel, carries: false, action: send)
                .disabled(pit.boss.subjectBeingRead != nil || trouble == .doneForToday)
                .padding(.bottom, 8)
        }
    }

    // MARK: Words

    private func changedNote(since critique: PitBoss.Critique) -> String? {
        guard words.spoken != critique.words else { return nil }
        return "I’ve changed this \(subject.kind) since Pit Boss read it."
    }

    private var backTo: String {
        switch subject {
        case .trade: "Trade"
        case .day(let day): day.name
        }
    }

    private var about: String {
        switch subject {
        case .trade(let id):
            guard let trade = pit.ledger.book.trades.first(where: { $0.id == id }) else { return "Pit Boss" }
            let side = trade.side.rawValue.capitalized
            return "Pit Boss on \(trade.result.signedDollars), \(side) \(trade.market)"
        case .day(let day):
            return "Pit Boss on \(day.name), \(day.short)"
        }
    }

    private var sendLabel: String {
        if pit.boss.subjectBeingRead == subject { return "Reading it" }
        if trouble == .doneForToday { return "Done for today" }
        return "Send these words"
    }

    private func explanation(of trouble: PitBoss.Trouble) -> String {
        switch trouble {
        case .signedOut: "I’m signed out, so nothing was read."
        case .offline: "No answer came back. I can try again when there’s a connection."
        case .doneForToday: "Pit Boss is done for today. I can ask again tomorrow."
        case .cannotAnswer: "Pit Boss can’t answer right now. I can try again later."
        }
    }

    // MARK: Actions

    private func goBack() {
        switch subject {
        case .trade(let id): pit.page = .trade(id)
        case .day(let day): pit.page = .day(day)
        }
    }

    private func send() {
        trouble = nil
        // What is on the page now, even if it changes while the answer is on its way.
        let sentWords = words.spoken
        Task {
            trouble = await pit.boss.ask(about: subject, words: sentWords)
            let answerIsHere = pit.boss.critique(of: subject)?.words == sentWords
            if trouble == nil, answerIsHere {
                hasNewAnswer = true
                isAskingAgain = false
            }
        }
    }
}
