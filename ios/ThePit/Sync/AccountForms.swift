import SwiftUI

extension Sync.SignInProblem {
    /// What the trader reads, in place of the question.
    var words: String {
        let app = Bundle.main.appName
        return switch self {
        case .wrong: "That name and password don’t match."
        case .offline: "Couldn’t reach \(app). Try again when there’s a connection."
        case .someoneElse(let other): "This iPhone holds the journal of \(other). Delete it under My data before signing in as someone else."
        case .unconfirmed: "Open the link in the email from \(app) first, then sign in."
        case .taken: "Someone already has that name."
        case .emailTaken: "That email already has an account. Sign in instead."
        case .easyPassword: "That password is too easy to guess. Try a longer one."
        case .badEmail: "That email doesn’t look right."
        case .tooMany: "Too many tries. Wait a few minutes."
        case .said(let words): words
        case .broken: "Something went wrong on \(app)’s side. Try again later."
        }
    }
}

/// One line to type in, on red.
private struct Field<Input: View>: View {
    @ViewBuilder let input: Input
    var body: some View {
        input.font(.pitBold(26)).tint(Color.panelMark).textInputAutocapitalization(.never).autocorrectionDisabled().frame(minHeight: 52)
            .overlay(alignment: .bottom) { Rectangle().frame(height: 2).accessibilityHidden(true) }
    }
}

private func hint(_ text: String) -> Text { Text(text).foregroundStyle(Color.panelInk.opacity(0.8)) }

/// The first keyboard takes a moment to load and holds everything up, so the page shows first.
@MainActor private func keyboard(_ motion: Motion) async {
    try? await Task.sleep(for: .seconds(motion.moving ? 0.6 * Motion.pace : 0.05))
}

struct SignInView: View {
    let done: () -> Void
    @Environment(Pit.self) private var pit
    @State private var typed = ""
    @State private var password = ""
    @State private var problem: String?
    @State private var working = false
    @State private var forgot = false
    @FocusState private var focus: Place?
    private enum Place { case name, password }

    private var name: String { typed.trimmingCharacters(in: .whitespaces) }
    private var ready: Bool { !name.isEmpty && !password.isEmpty && !working }

    var body: some View {
        if forgot {
            ForgotView(email: name.contains("@") ? name : "", back: { pit.motion.move(); forgot = false }, cancel: done)
        } else {
            Asking(left: "Sign in", cancel: done, phrases: [.app("I’m"), name.isEmpty ? .blank : .mine(name)], largest: 64) {
                Tray(question: problem ?? "The same as on the website.") {
                    Field { TextField("", text: $typed, prompt: hint("Email or username")) }
                        .textContentType(.username).keyboardType(.emailAddress).submitLabel(.next)
                        .focused($focus, equals: .name).onSubmit { focus = .password }.accessibilityLabel("Email or username")
                    HStack {
                        SecureField("", text: $password, prompt: hint("Password"))
                            .font(.pitBold(26)).tint(Color.panelMark).textContentType(.password).submitLabel(.go)
                            .focused($focus, equals: .password).onSubmit(signIn).accessibilityLabel("Password")
                        Button("I forgot it") { pit.motion.move(); forgot = true }.font(.pitLabel(16)).buttonStyle(Reach(.trailing))
                    }
                    .overlay(alignment: .bottom) { Rectangle().frame(height: 2).accessibilityHidden(true) }
                    Main(label: working ? "Signing in" : "Sign in", carries: false, action: signIn).disabled(!ready).padding(.vertical, 12)
                }
            }
            .task { await keyboard(pit.motion); if focus == nil { focus = .name } }
        }
    }

    private func signIn() {
        guard ready else { return }
        working = true
        problem = nil
        Task {
            let failed = await pit.sync.signIn(name, password: password)
            problem = failed?.words
            if failed == .wrong { password = "" }
            working = false
            if failed == nil { done() }
        }
    }
}

/// Sends the email. The new password is chosen on the website, where the link leads.
private struct ForgotView: View {
    @State var email: String
    let back: () -> Void
    let cancel: () -> Void
    @Environment(Pit.self) private var pit
    @State private var problem: String?
    @State private var working = false
    @State private var sent = false
    @FocusState private var focused: Bool

    private var address: String { email.trimmingCharacters(in: .whitespaces) }
    private var ready: Bool { address.contains("@") && !working }

    var body: some View {
        if sent {
            Asking(left: "Sign in", cancel: cancel, phrases: [.app("If"), .mine(address), .app("has an account, a link is on its way. It opens the website, where I choose a new password.")], largest: 50) {
                Tray(question: "Then I sign in here with the new one.") { Main(label: "Back to signing in", carries: false, action: back).padding(.vertical, 12) }
            }
        } else {
            Asking(left: "Sign in", back: back, cancel: cancel, phrases: [.app("I forgot"), .mine("my password.")], largest: 64) {
                Tray(question: problem ?? "Where should the link go?") {
                    Field { TextField("", text: $email, prompt: hint("Email")) }
                        .textContentType(.username).keyboardType(.emailAddress).submitLabel(.send)
                        .focused($focused).onSubmit(send).accessibilityLabel("Email")
                    Main(label: working ? "Sending" : "Send me a link", carries: false, action: send).disabled(!ready).padding(.vertical, 12)
                }
            }
            .task { await keyboard(pit.motion); focused = true }
        }
    }

    private func send() {
        guard ready else { return }
        working = true
        problem = nil
        Task {
            problem = await pit.sync.forgot(email: address)?.words
            if problem == nil { pit.motion.move(); sent = true }
            working = false
        }
    }
}

/// A new account: what to be called, then how to sign in.
struct SignUpView: View {
    let done: () -> Void
    @Environment(Pit.self) private var pit
    private enum Step { case name, rest, email }
    @State private var step = Step.name
    /// As typed. Changing it under someone's fingers loses letters, so the sentence above shows what it becomes.
    @State private var wanted = ""
    @State private var typed = ""
    @State private var password = ""
    @State private var problem: String?
    @State private var working = false
    @FocusState private var focus: Place?
    private enum Place { case name, email, password }

    private var name: String { Sync.username(wanted) }
    private var email: String { typed.trimmingCharacters(in: .whitespaces) }
    private var ready: Bool { email.contains("@") && !password.isEmpty && !working }

    var body: some View {
        switch step {
        case .name:
            Asking(left: "New account", cancel: done, phrases: [.app("Call me"), name.isEmpty ? .blank : .mine(name)], largest: 84) {
                Tray(question: problem ?? "Other traders see this name on the website. Letters, numbers and _.") {
                    Field { TextField("", text: $wanted, prompt: hint("Username")) }
                        .textContentType(.username).keyboardType(.asciiCapable).submitLabel(.next)
                        .onChange(of: wanted) { problem = nil }
                        .focused($focus, equals: .name).onSubmit(check).accessibilityLabel("Username")
                    Main(label: working ? "Checking" : name.count < 3 ? "At least 3 letters" : "Next", carries: false, action: check).disabled(name.count < 3 || working).padding(.vertical, 12)
                }
            }
            .task { await keyboard(pit.motion); if focus == nil { focus = .name } }
        case .rest:
            Asking(left: "New account", back: { problem = nil; pit.motion.move(); step = .name }, cancel: done, phrases: [.app("I’m"), .mine(name + ".")], largest: 64) {
                Tray(question: problem ?? "How I’ll sign in, here and on the website.") {
                    Field { TextField("", text: $typed, prompt: hint("Email")) }
                        .textContentType(.emailAddress).keyboardType(.emailAddress).submitLabel(.next)
                        .focused($focus, equals: .email).onSubmit { focus = .password }.accessibilityLabel("Email")
                    Field { SecureField("", text: $password, prompt: hint("New password")) }
                        .textContentType(Self.suggesting ? .newPassword : nil).submitLabel(.go)
                        .focused($focus, equals: .password).onSubmit(make).accessibilityLabel("New password")
                    Main(label: working ? "Making it" : "Make my account", carries: false, action: make).disabled(!ready).padding(.vertical, 12)
                }
            }
            .task { await keyboard(pit.motion); if focus == nil { focus = .email } }
        case .email:
            Asking(left: "New account", cancel: done, phrases: [.app("One more thing: I open the link sent to"), .mine(email + ".")], largest: 50) {
                Tray(question: "Then I sign in here.") { Main(label: "Done", carries: false, action: done).padding(.vertical, 12) }
            }
        }
    }

    /// The simulator covers the field with its own password suggestion, which a test can't get past.
    private static var suggesting: Bool {
        #if DEBUG
        !ProcessInfo.processInfo.arguments.contains("-server")
        #else
        true
        #endif
    }

    private func check() {
        guard name.count >= 3, !working else { return }
        working = true
        problem = nil
        Task {
            problem = await pit.sync.isTaken(name)?.words
            if problem == nil { pit.motion.move(); step = .rest }
            working = false
        }
    }

    private func make() {
        guard ready else { return }
        working = true
        problem = nil
        Task {
            switch await pit.sync.signUp(username: name, email: email, password: password) {
            case .signedIn: done()
            case .checkEmail: pit.motion.move(); step = .email
            case .failed(let why): problem = why.words
            }
            working = false
        }
    }
}
