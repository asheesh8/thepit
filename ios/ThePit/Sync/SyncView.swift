import SwiftUI

/// The trader's ThePit account: what goes there, and how to stop it.
struct SyncView: View {
    @Environment(Pit.self) private var pit
    private enum Way { case signIn, signUp, delete }
    @State private var way: Way?
    @State private var working = false
    /// Said once, when something the trader tapped didn't work.
    @State private var problem: String?
    private var name: String { Bundle.main.appName }

    var body: some View {
        let sync = pit.sync
        switch way {
        case .signIn: SignInView { go(nil) }
        case .signUp: SignUpView { go(nil) }
        case .delete:
            HoldPage(left: "\(name) account", phrases: [.app("Delete"), .mine("my \(name) account"), .app("and everything in it on the website: my trades, posts and pictures. What’s on this iPhone stays here.")],
                     label: "Hold to delete", cancel: { go(nil) }) {
                work("Couldn’t reach \(name). My account is still there.") { let gone = await sync.deleteAccount(); go(nil); return gone }
            }
            .disabled(working)
        case nil:
            Screen {
                TopBar(left: "\(name) account") { Button("Done") { pit.page = .settings }.buttonStyle(Reach(.trailing)) }
            } content: {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if sync.isOn { on(sync) } else { off(sync) }
                    }
                    .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
                }
            } panel: {
                if sync.isOn {
                    let checkIns = sync.known?.checkIns == true
                    Plain(label: checkIns ? "Stop sending my check-ins" : "Send my check-ins too") {
                        work("Couldn’t reach \(name). Nothing has changed.") { await sync.send(checkIns: !checkIns) }
                    }
                    Rule(faint: true)
                    HStack {
                        Plain(label: "Send now") { work(nil) { await sync.now(everything: true); return true } }
                        Spacer()
                        Plain(label: "Sign out") { work(nil) { await sync.signOut(); return true } }
                    }
                } else {
                    Main(label: "Sign in") { go(.signIn) }.padding(.vertical, 8)
                    // This iPhone already holds someone's journal when they are only signed out.
                    if sync.known == nil { Plain(label: "Make an account") { go(.signUp) } }
                }
                Rule(faint: true)
            }
            .disabled(working)
        }
    }

    @ViewBuilder private func on(_ sync: Sync) -> some View {
        Words([.app("My journal is on this iPhone"), .mine("and in my account.")], size: 48)
        if let problem { Words([.mine(problem)], size: 25) }
        Words(status(sync), size: 25)
        Words(sync.known?.checkIns == true
              ? [.app("My check-ins go too: sleep, mood, arguments, and whether I was drinking, high or sick. If I stop, they’re taken out of my account and stay here.")]
              : [.app("My check-ins aren’t sent. They say how I slept, how I felt, and whether I was drinking, high or sick."), .mine("If I lose this iPhone, only its own backup can bring them back.")], size: 25)
        if !sync.website.trades(besides: pit.ledger.book.trades).isEmpty {
            Words([.app("Trades I wrote on the website are in my log too. They don’t count toward my stop.")], size: 25)
        }
        Rule()
        Plain(label: "Delete my account") { go(.delete) }
    }

    @ViewBuilder private func off(_ sync: Sync) -> some View {
        if sync.trouble == .signedOut {
            Words([.app("I’m signed out."), .mine("Nothing is being sent.")], size: 48)
        } else {
            Words([.app("Keep a copy"), .mine("in my \(name) account.")], size: 48)
        }
        Words([.app("My trades show in my journal on the website, where only I see them until I share one. My strategies and tests go too. A new iPhone gets everything back.")], size: 25)
        Words([.app("Check-ins and chart pictures aren’t sent."), .mine("If I lose this iPhone, only its own backup can bring them back."), .app("I can choose to send the check-ins too.")], size: 25)
        Words([.app("Other traders can’t see any of it. The people who run \(name)’s server could.")], size: 25)
    }

    private func status(_ sync: Sync) -> [Phrase] {
        let who: [Phrase] = [.app("Signed in as"), .mine((sync.known?.email ?? "") + ".")]
        switch sync.trouble {
        case .offline: return who + [.app("No connection right now. What I write is kept here and sent later.")]
        case .broken, .signedOut: return who + [.app("The last try didn’t work. Everything is still on this iPhone.")]
        case nil: break
        }
        guard let at = sync.known?.at else { return who }
        var time = Date.FormatStyle(date: .omitted, time: .shortened)
        if !Calendar.current.isDate(at, inSameDayAs: Clock.now) { time = Date.FormatStyle(date: .abbreviated, time: .shortened) }
        return who + [.app("Last sent"), .mine(at.formatted(time) + ".")]
    }

    /// Another page takes this one's place.
    private func go(_ next: Way?) {
        pit.motion.cross()
        way = next
    }

    private func work(_ failed: String?, _ job: @escaping () async -> Bool) {
        guard !working else { return }
        working = true
        problem = nil
        Task {
            if await !job() { problem = failed }
            working = false
        }
    }
}
