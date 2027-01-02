import SwiftUI

struct SignUpForm: View {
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
