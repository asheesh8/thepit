import Foundation

/// What can go wrong with an account, and the checks that need no sign-in.
extension Sync {
    enum SignInProblem: Equatable {
        case wrong, offline
        case someoneElse(String)
        case broken
        case unconfirmed, taken, emailTaken, easyPassword, badEmail, tooMany
        /// Words from the server itself.
        case said(String)
    }
    enum SignUp: Equatable {
        case signedIn, checkEmail
        case failed(SignInProblem)
    }

    /// The website's own rule: letters, numbers and _, 3 to 15 of them.
    nonisolated static func username(_ typed: String) -> String {
        String(typed.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) || $0 == "_" }.prefix(15))
    }

    func isTaken(_ username: String) async -> SignInProblem? {
        do { return try await server?.isTaken(username: username) == true ? .taken : nil } catch {
            return Self.problem(error)
        }
    }

    /// Says the same whether or not anyone has that email.
    func forgot(email: String) async -> SignInProblem? {
        do {
            try await server?.forgot(email: email)
            return nil
        } catch { return Self.problem(error) }
    }

    static func problem(_ error: Error) -> SignInProblem {
        switch error {
        case Server.Failure.refused: .wrong
        case Server.Failure.unreachable: .offline
        case Server.Failure.said(let words): .said(words)
        case Server.Failure.turnedDown(_, let code):
            switch code {
            case "email_not_confirmed": .unconfirmed
            case "weak_password": .easyPassword
            case "user_already_exists", "email_exists": .emailTaken
            case "email_address_invalid", "validation_failed": .badEmail
            case "over_email_send_rate_limit", "over_request_rate_limit": .tooMany
            default: .broken
            }
        default: .broken
        }
    }
}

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
