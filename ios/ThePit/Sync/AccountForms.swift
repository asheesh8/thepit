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

/// The first keyboard takes a moment to load and holds everything up, so the page shows first.
@MainActor private func keyboard(_ motion: Motion) async {
    try? await Task.sleep(for: .seconds(motion.moving ? 0.4 * Motion.pace : 0.05))
}

/// Sign in, make an account and forgot password all look like this: what I get, the boxes to fill in, one button.
private struct FormPage<Fields: View, Others: View>: View {
    let to: String
    let back: () -> Void
    let title: String
    let gives: String
    var problem: String?
    let button: String
    var ready = true
    /// The last box is being typed in, so the button under it comes into sight above the keyboard.
    var nearEnd = false
    let action: () -> Void
    @ViewBuilder var fields: Fields
    @ViewBuilder var others: Others
    @Environment(Motion.self) private var motion: Motion?

    var body: some View {
        VStack(spacing: 0) {
            BackBar(to: to, back: back) { EmptyView() }.modifier(Arrives(part: .bar))
            ScrollViewReader { page in
                ScrollUnderBar {
                    VStack(alignment: .leading, spacing: 10) {
                        LargeTitle(text: title, size: 36)
                        Text(gives).font(.custom(PitFont.regular, size: 18, relativeTo: .body)).fixedSize(
                            horizontal: false,
                            vertical: true
                        ).padding(.bottom, 8)
                        fields
                        if let problem {
                            Text(problem).font(.pitButton(17)).fixedSize(horizontal: false, vertical: true).padding(
                                .vertical,
                                2
                            )
                        }
                        PanelButton(label: button, action: action).disabled(!ready).opacity(ready ? 1 : 0.45).padding(
                            .bottom,
                            8
                        ).id("button")
                        others
                    }
                    .padding(.horizontal, 24).padding(.top, 6).padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
                .task(id: nearEnd) {
                    guard nearEnd else { return }
                    // Once the keyboard is up, or there is nothing to get clear of.
                    try? await Task.sleep(for: .seconds(0.35))
                    if !Task.isCancelled {
                        withAnimation(.easeOut(duration: 0.2)) { page.scrollTo("button", anchor: .bottom) }
                    }
                }
            }
            .modifier(Arrives(part: .page))
        }
        .foregroundStyle(Color.ink)
        .background {
            Paper()
            // There is no panel here, so the one on the page before slides out at the bottom.
            Color.clear.ignoresSafeArea().onGeometryChange(for: CGFloat.self) {
                $0.frame(in: .global).maxY
            } action: {
                motion?.panel = $0
            }
        }
        .onChange(of: problem) { _, new in if let new { AccessibilityNotification.Announcement(new).post() } }
    }
}

/// A second choice under the button.
private struct Other: View {
    let label: String
    var edge = Alignment.leading
    let action: () -> Void
    var body: some View {
        Button(action: action) { Text(label).font(.pitButton(17)).underline() }.buttonStyle(Reach(edge))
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
                        Other(label: "Make an account", action: signUp)
                        if !type.isAccessibilitySize { Spacer(minLength: 12) }
                    }
                    Other(
                        label: "Forgot password",
                        edge: signedOut || type.isAccessibilitySize ? .leading : .trailing,
                        action: forgot
                    )
                }
                Other(label: "What gets sent", action: sent)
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

private struct SignUpForm: View {
    let back: () -> Void
    @Environment(Pit.self) private var pit
    /// As typed. Changing it under someone's fingers loses letters, so a line below shows what it becomes.
    @State private var wanted = ""
    @State private var typed = ""
    @State private var password = ""
    @State private var problem: String?
    @State private var working = false
    @State private var checkEmail = false
    /// Said at the name itself.
    @State private var taken: String?
    @FocusState private var focus: Place?
    private enum Place { case name, email, password }

    private var name: String { Sync.username(wanted) }
    private var email: String { typed.trimmingCharacters(in: .whitespaces) }
    private var ready: Bool { name.count >= 3 && email.contains("@") && !password.isEmpty && !working }
    private var note: String {
        if wanted.isEmpty { return "Other traders see this name." }
        if name.count < 3 { return "At least 3 letters or numbers." }
        return name == wanted ? "Other traders see this name." : "Other traders see \(name)."
    }

    var body: some View {
        if checkEmail {
            FormPage(
                to: "Sign in",
                back: back,
                title: "Check my email",
                gives: "I open the link sent to \(email). Then I sign in here.",
                button: "Back to signing in",
                action: back
            ) {
            } others: {
            }
        } else {
            FormPage(
                to: "Sign in",
                back: back,
                title: "Make an account",
                gives: "It works here and on the website.",
                problem: problem,
                button: working ? "Making it" : "Make my account",
                ready: ready,
                nearEnd: focus == .password,
                action: make
            ) {
                Field(label: "Username", active: focus == .name, note: note, problem: taken, focus: { focus = .name }) {
                    TextField("", text: $wanted)
                        .textContentType(.username).keyboardType(.asciiCapable).textInputAutocapitalization(.never)
                        .autocorrectionDisabled().submitLabel(.next)
                        .onChange(of: wanted) { taken = nil }
                        .focused($focus, equals: .name).onSubmit { focus = .email }
                }
                Field(label: "Email", active: focus == .email, focus: { focus = .email }) {
                    TextField("", text: $typed)
                        .textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                        .autocorrectionDisabled().submitLabel(.next)
                        .focused($focus, equals: .email).onSubmit { focus = .password }
                }
                Field(label: "New password", active: focus == .password, focus: { focus = .password }) {
                    SecureField("", text: $password)
                        .textContentType(Self.suggesting ? .newPassword : nil).submitLabel(.go)
                        .focused($focus, equals: .password).onSubmit(make)
                }
            } others: {
            }
            .task {
                await keyboard(pit.motion)
                if focus == nil { focus = .name }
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

    private func make() {
        guard ready else { return }
        working = true
        problem = nil
        Task {
            defer { working = false }
            if let why = await pit.sync.isTaken(name) {
                if why == .taken {
                    taken = why.words
                    focus = .name
                    AccessibilityNotification.Announcement(why.words).post()
                } else {
                    problem = why.words
                }
                return
            }
            switch await pit.sync.signUp(username: name, email: email, password: password) {
            case .signedIn: break
            case .checkEmail:
                pit.motion.cross()
                checkEmail = true
            case .failed(let why): problem = why.words
            }
        }
    }
}

/// Read before signing in, and any time after.
struct WhatIsSent: View {
    let to: String
    let back: () -> Void

    private var parts: [(name: String, first: String, rest: String)] {
        let app = Bundle.main.appName
        return [
            ("My trades", "Sent", "to my journal on the website, where only I see them until I share one."),
            (
                "My accounts, days and notes", "Sent,",
                "so a new iPhone gets everything back. Nobody sees them on the website."
            ),
            (
                "My check-ins", "Not sent unless I turn it on.",
                "They say how I slept, how I felt, and whether I was drinking, high or sick."
            ),
            ("My chart pictures", "Not sent.", "If I lose this iPhone, only its own backup can bring them back."),
            ("Who can see it", "Other traders can’t.", "The people who run \(app)’s server could."),
        ]
    }

    var body: some View {
        Screen {
            OpenedTop(title: "What gets sent", to: to, back: back)
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Block {
                        ForEach(Array(parts.enumerated()), id: \.element.name) { index, part in
                            if index > 0 { Hair() }
                            Explained(name: part.name, first: part.first, rest: part.rest)
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
        }
    }
}
