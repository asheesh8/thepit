import SwiftUI

/// The trader's ThePit account: what goes there, and how to stop it.
struct SyncView: View {
    @Environment(Pit.self) private var pit
    @State private var signingIn = false
    @State private var working = false
    /// Said once, when something the trader tapped didn't work.
    @State private var problem: String?
    private var name: String { Bundle.main.appName }

    var body: some View {
        let sync = pit.sync
        if signingIn {
            SignInView { signingIn = false }
        } else {
            Screen {
                TopBar(left: "\(name) account") { Button("Done") { pit.page = .settings }.frame(minWidth: 44, minHeight: 44, alignment: .trailing) }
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
                        Plain(label: "Send now") { work(nil) { await sync.now(); return true } }
                        Spacer()
                        Plain(label: "Sign out") { work(nil) { await sync.signOut(); return true } }
                    }
                } else {
                    Main(label: "Sign in") { signingIn = true }.padding(.vertical, 8)
                }
                Rule(faint: true)
            }
            .disabled(working)
        }
    }

    @ViewBuilder private func on(_ sync: Sync) -> some View {
        Words([.app("My journal is on this iPhone"), .mine("and in my account.")], size: 56)
        if let problem { Words([.mine(problem)], size: 25) }
        Words(status(sync), size: 25)
        Words(sync.known?.checkIns == true
              ? [.app("My check-ins go too: sleep, mood, arguments, and whether I was drinking, high or sick. If I stop, they’re taken out of my account and stay here.")]
              : [.app("My check-ins stay on this iPhone. They say how I slept, how I felt, and whether I was drinking, high or sick."), .mine("If I lose this iPhone, I lose them.")], size: 25)
    }

    @ViewBuilder private func off(_ sync: Sync) -> some View {
        if sync.trouble == .signedOut {
            Words([.app("I’m signed out."), .mine("Nothing is being sent.")], size: 56)
        } else {
            Words([.app("Keep a copy"), .mine("in my \(name) account.")], size: 56)
        }
        Words([.app("My trades show in my journal on the website, where only I see them until I share one. My strategies, tests, accounts, fees and notes are kept too, so a new iPhone gets everything back.")], size: 25)
        Words([.app("Check-ins and chart pictures stay on this iPhone."), .mine("If I lose it, I lose them."), .app("I can choose to send the check-ins too.")], size: 25)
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

private struct SignInView: View {
    let done: () -> Void
    @Environment(Pit.self) private var pit
    @State private var email = ""
    @State private var password = ""
    @State private var problem: String?
    @State private var working = false
    @FocusState private var focus: Field?
    private enum Field { case email, password }

    private var ready: Bool { email.contains("@") && !password.isEmpty && !working }

    var body: some View {
        Asking(left: "Sign in", cancel: done, phrases: [.app("I’m"), email.isEmpty ? .blank : .mine(email.trimmingCharacters(in: .whitespaces))], largest: 64) {
            Tray(question: problem ?? "The email and password I use on the website.") {
                field { TextField("", text: $email, prompt: prompt("Email")) }
                    .textContentType(.username).keyboardType(.emailAddress).submitLabel(.next)
                    .focused($focus, equals: .email).onSubmit { focus = .password }.accessibilityLabel("Email")
                field { SecureField("", text: $password, prompt: prompt("Password")) }
                    .textContentType(.password).submitLabel(.go)
                    .focused($focus, equals: .password).onSubmit(signIn).accessibilityLabel("Password")
                Main(label: working ? "Signing in" : "Sign in", action: signIn).disabled(!ready).padding(.vertical, 12)
            }
        }
        .onAppear { focus = .email }
    }

    private func prompt(_ text: String) -> Text { Text(text).foregroundStyle(.white.opacity(0.8)) }

    private func field<F: View>(@ViewBuilder _ field: () -> F) -> some View {
        field().font(.pitBold(26)).tint(.white).textInputAutocapitalization(.never).autocorrectionDisabled().frame(minHeight: 52)
            .overlay(alignment: .bottom) { Rectangle().frame(height: 2).accessibilityHidden(true) }
    }

    private func signIn() {
        guard ready else { return }
        working = true
        problem = nil
        Task {
            switch await pit.sync.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password) {
            case nil: done()
            case .wrong: password = ""; problem = "That email and password don’t match."
            case .offline: problem = "Couldn’t reach \(Bundle.main.appName). Try again when there’s a connection."
            case .someoneElse(let other): problem = "This iPhone holds the journal of \(other). Delete it under My data before signing in as someone else."
            case .broken: problem = "Something went wrong on \(Bundle.main.appName)’s side. Try again later."
            }
            working = false
        }
    }
}
