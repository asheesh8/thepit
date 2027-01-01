import SwiftUI

/// The row that leads to the trader's ThePit account. Nothing shows until the app has a server.
struct AccountRow: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        if pit.sync.server != nil {
            BlockRow(name: "My \(Bundle.main.appName) account", value: pit.sync.isOn ? "Signed in" : pit.sync.trouble == .signedOut ? "Signed out" : "Sign in") { pit.page = .sync }
        }
    }
}

/// On an empty journal, for someone who already writes on the website.
struct BringWebsiteTrades: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        if pit.sync.server != nil, !pit.sync.isOn {
            Block { BlockRow(name: "Trades I saved on the website", value: "Bring them in") { pit.page = .sync } }
        }
    }
}

/// The trader's ThePit account: signing in, what goes there, and how to stop it.
struct SyncView: View {
    @Environment(Pit.self) private var pit
    private enum Way { case sent, delete }
    @State private var way: Way?
    @State private var working = false
    /// Said once, when something the trader tapped didn't work.
    @State private var problem: String?
    private var name: String { Bundle.main.appName }
    /// An empty journal leads here too.
    private var to: String { pit.tab == .log ? "Log" : "Settings" }

    var body: some View {
        let sync = pit.sync
        if !sync.isOn {
            // Signing in again starts at the account's own page, not where it was left.
            SignInView(to: to, back: leave).onAppear { way = nil }
        } else if way == .delete {
            HoldPage(left: "\(name) account", phrases: [.app("Delete"), .mine("my \(name) account"), .app("and everything in it on the website: my trades, posts and pictures. What’s on this iPhone stays here.")],
                     label: "Hold to delete", cancel: { go(nil) }) {
                work("Couldn’t reach \(name). My account is still there.") { let gone = await sync.deleteAccount(); go(nil); return gone }
            }
            .disabled(working)
        } else if way == .sent {
            WhatIsSent(to: "My \(name) account") { go(nil) }
        } else {
            Screen {
                BackBar(to: to, back: leave) { EmptyView() }
            } content: {
                ScrollView { VStack(alignment: .leading, spacing: 12) { account(sync) }.padding(.vertical, 12) }.background(Color.ground)
            } panel: {
                HStack(spacing: 10) {
                    PanelButton(label: "Send now") { work(nil) { await sync.now(everything: true); return true } }
                    PanelButton(label: "Sign out", filled: false) { work(nil) { await sync.signOut(); return true } }
                }
                .padding(.bottom, 10)
                Rule(faint: true)
            }
            .disabled(working)
        }
    }

    @ViewBuilder private func account(_ sync: Sync) -> some View {
        Text("My \(name) account").font(.pitButton(34)).tracking(-1).padding(.horizontal, 24).accessibilityAddTraits(.isHeader)
        if let problem { Block { said(problem) } }
        Block {
            BlockRow(name: "Signed in as", value: sync.known?.email ?? "", style: .over)
            Hair()
            BlockRow(name: "Last sent", value: last(sync), style: .over)
            if let trouble = trouble(sync) { Hair(); said(trouble) }
        }
        Block {
            Toggle(isOn: Binding { sync.known?.checkIns == true } set: { on in
                work("Couldn’t reach \(name). Nothing has changed.") { await sync.send(checkIns: on) }
            }) { Text("Send my check-ins too").font(.custom(PitFont.regular, size: 19, relativeTo: .body)) }
                .tint(Color.soft)
                .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 52)
            Hair()
            said(sync.known?.checkIns == true
                 ? "They say how I slept, how I felt, and whether I was drinking, high or sick. If I stop, they’re taken out of my account and stay here."
                 : "They aren’t sent now. If I lose this iPhone, only its own backup can bring them back.")
        }
        Block {
            BlockRow(name: "What gets sent") { go(.sent) }
            Hair()
            BlockRow(name: "Delete my account") { go(.delete) }
        }
        if !sync.website.trades(besides: pit.ledger.book.trades).isEmpty {
            Text("Trades I wrote on the website are in my log too. They don’t count toward my stop.")
                .font(.pitLabel(15)).foregroundStyle(Color.soft).padding(.horizontal, 26)
        }
    }

    private func said(_ text: String) -> some View {
        Text(text).font(.custom(PitFont.regular, size: 17, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 12)
    }

    private func last(_ sync: Sync) -> String {
        guard let at = sync.known?.at else { return "Not yet" }
        var time = Date.FormatStyle(date: .omitted, time: .shortened)
        if !Calendar.current.isDate(at, inSameDayAs: Clock.now) { time = Date.FormatStyle(date: .abbreviated, time: .shortened) }
        return at.formatted(time)
    }

    private func trouble(_ sync: Sync) -> String? {
        switch sync.trouble {
        case .offline: "No connection right now. What I write is kept here and sent later."
        case .broken, .signedOut: "The last try didn’t work. Everything is still on this iPhone."
        case nil: nil
        }
    }

    private func leave() { pit.page = pit.tab == .log ? .tabs : .settings }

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
