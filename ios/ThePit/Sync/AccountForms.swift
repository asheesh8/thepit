import SwiftUI

extension Sync.SignInProblem {
    /// What the trader reads, in place of the question.
    var words: String {
        let app = Bundle.main.appName
        return switch self {
        case .wrong: "That name and password don’t match."
        case .offline: "Couldn’t reach \(app). Try again when there’s a connection."
        case .someoneElse(let other):
            "This iPhone holds the journal of \(other). Delete it under My data before signing in as someone else."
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

/// Signing in, and the two things next to it.
struct SignInView: View {
    /// The page this was opened from.
    let to: String
    let back: () -> Void
    @Environment(Pit.self) private var pit
    private enum Way { case signIn, signUp, forgot, sent }
    @State private var way = Way.signIn
    /// Carried along, so nobody types it twice.
    @State private var typed = ""

    var body: some View {
        switch way {
        case .signIn:
            SignInForm(
                to: to,
                back: back,
                typed: $typed,
                signUp: { go(.signUp) },
                forgot: { go(.forgot) },
                sent: { go(.sent) }
            )
        case .signUp: SignUpForm(back: { go(.signIn) })
        case .forgot: ForgotForm(email: typed.contains("@") ? typed : "", back: { go(.signIn) })
        case .sent: WhatIsSent(to: "Sign in") { go(.signIn) }
        }
    }

    private func go(_ next: Way) {
        pit.motion.cross()
        way = next
    }
}

private struct SignInForm: View {
    let to: String
    let back: () -> Void
    @Binding var typed: String
    let signUp: () -> Void
    let forgot: () -> Void
    let sent: () -> Void
    @Environment(Pit.self) private var pit
    @Environment(\.dynamicTypeSize) private var type
    @State private var password = ""
    @State private var problem: String?
    @State private var working = false
    @FocusState private var focus: Place?
    private enum Place { case name, password }

    private var name: String { typed.trimmingCharacters(in: .whitespaces) }
    private var ready: Bool { !name.isEmpty && !password.isEmpty && !working }
    /// This iPhone already holds someone's journal when they are only signed out.
    private var signedOut: Bool { pit.sync.known != nil }

    var body: some View {
        FormPage(
            to: to,
            back: back,
            title: "Sign in to \(Bundle.main.appName)",
            gives: signedOut
                ? "I’m signed out. Nothing is being sent. My journal on this iPhone still works."
                : "For the Floor, chats and a copy of my journal. The journal works without it.",
            problem: problem,
            button: working ? "Signing in" : "Sign in",
            ready: ready,
            nearEnd: focus == .password,
            action: signIn
        ) {
            Field(label: "Email or username", active: focus == .name, focus: { focus = .name }) {
                TextField("", text: $typed)
                    .textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                    .autocorrectionDisabled().submitLabel(.next)
                    .focused($focus, equals: .name).onSubmit { focus = .password }
            }
            Field(label: "Password", active: focus == .password, focus: { focus = .password }) {
                SecureField("", text: $password)
                    .textContentType(.password).submitLabel(.go)
                    .focused($focus, equals: .password).onSubmit(signIn)
            }
        } others: {
            VStack(alignment: .leading, spacing: 4) {
                let layout =
                    type.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
                layout {
                    if !signedOut {
                        OtherWay(label: "Make an account", action: signUp)
                        if !type.isAccessibilitySize { Spacer(minLength: 12) }
                    }
                    OtherWay(
                        label: "Forgot password",
                        edge: signedOut || type.isAccessibilitySize ? .leading : .trailing,
                        action: forgot
                    )
                }
                OtherWay(label: "What gets sent", action: sent)
            }
        }
    }

    private func signIn() {
        guard ready else { return }
        working = true
        problem = nil
        Task {
            // Once it works, the account's own page takes this one's place.
            let failed = await pit.sync.signIn(name, password: password)
            problem = failed?.words
            if failed == .wrong {
                password = ""
                focus = .password
            }
            working = false
        }
    }
}

/// Sends the email. The new password is chosen on the website, where the link leads.
private struct ForgotForm: View {
    @State var email: String
    let back: () -> Void
    @Environment(Pit.self) private var pit
    @State private var problem: String?
    @State private var working = false
    @State private var sent = false
    @FocusState private var focused: Bool

    private var address: String { email.trimmingCharacters(in: .whitespaces) }
    private var ready: Bool { address.contains("@") && !working }

    var body: some View {
        if sent {
            FormPage(
                to: "Sign in",
                back: back,
                title: "Check my email",
                gives:
                    "If \(address) has an account, a link is on its way. It opens the website, where I choose a new password. Then I sign in here with it.",
                button: "Back to signing in",
                action: back
            ) {
            } others: {
            }
        } else {
            FormPage(
                to: "Sign in",
                back: back,
                title: "Forgot password",
                gives: "I get an email with a link to choose a new one.",
                problem: problem,
                button: working ? "Sending" : "Send me a link",
                ready: ready,
                action: send
            ) {
                Field(label: "Email", active: focused, focus: { focused = true }) {
                    TextField("", text: $email)
                        .textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                        .autocorrectionDisabled().submitLabel(.send)
                        .focused($focused).onSubmit(send)
                }
            } others: {
            }
            .task {
                await keyboard(pit.motion)
                focused = true
            }
        }
    }

    private func send() {
        guard ready else { return }
        working = true
        problem = nil
        Task {
            problem = await pit.sync.forgot(email: address)?.words
            if problem == nil {
                pit.motion.cross()
                sent = true
            }
            working = false
        }
    }
}
