import Foundation
import Observation

/// A blunt read of one trade or one closed day, by an AI. It gets only the words the trader has seen and sent.
/// What it answers is kept on this iPhone and is never synced.
@Observable
final class PitBoss {
    enum Subject: Hashable {
        case trade(UUID), day(TradingDay)
        var key: String {
            switch self {
            case .trade(let id): "trade \(id.key)"
            case .day(let day): "day \(day.key)"
            }
        }
        var about: String { if case .trade = self { "trade" } else { "day" } }
    }

    struct Critique: Codable, Equatable {
        /// What was sent, so the answer can always be read beside it.
        var words: String
        var text: String
        var at: Date
        /// Nil when the reply is no critique, such as when the trader needs kind words instead. Then `text` is all there is.
        var parts: Parts?

        /// The text as paragraphs, without the marks an AI sometimes writes around words.
        var paragraphs: [String] { Self.paragraphs(text) }

        static func paragraphs(_ text: String) -> [String] {
            text.replacing(#/[*`]+/#, with: "").split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "# \t")) }.filter { !$0.isEmpty }
        }
    }

    /// A critique as the server names its parts. Never worked out from the text.
    struct Parts: Codable, Equatable {
        var verdict: String
        var happened: String
        /// Nil when there was nothing to praise.
        var right: String?
        var next: String

        /// What goes under the verdict, each with its label.
        var labeled: [(label: String, text: String)] {
            [("What happened", happened), ("What you did right", right ?? ""), ("One thing for next time", next)]
                .map { ($0.0, Critique.paragraphs($0.1).joined(separator: " ")) }.filter { !$0.1.isEmpty }
        }
    }

    struct Answer: Decodable { var text: String; var parts: Parts? }

    enum Trouble: Error, Equatable { case signedOut, offline, enough, broken }

    private struct Saved: Codable, Equatable {
        /// When the trader agreed to send words to the AI. Nil until then, and nothing is sent.
        var agreed: Date?
        var critiques: [String: Critique] = [:]
    }

    /// The most the server reads at once.
    static let limit = 3000
    static var home: URL { URL.applicationSupportDirectory.appending(path: "pit-boss.json") }

    private var saved: Saved
    /// What it is reading right now.
    private(set) var reading: Subject?
    /// An answer didn't reach the phone's storage. It is shown, and lost when the app closes.
    private(set) var saveFailed = false
    @ObservationIgnored private let file: URL
    @ObservationIgnored private let sync: Sync
    @ObservationIgnored private let ledger: Ledger
    /// Goes up when everything is deleted, so an answer that was on its way is thrown out.
    @ObservationIgnored private var turn = 0

    init(file: URL = PitBoss.home, sync: Sync, ledger: Ledger) {
        self.file = file; self.sync = sync; self.ledger = ledger
        saved = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        tidy()
    }

    var agreed: Bool { saved.agreed != nil }
    var critiques: [String: Critique] { saved.critiques }
    func critique(_ subject: Subject) -> Critique? { saved.critiques[subject.key] }

    func agree() { if !agreed { saved.agreed = Clock.now; save() } }

    /// Sends the words and keeps the answer. Nothing leaves the phone before the trader has agreed.
    @MainActor func ask(_ subject: Subject, words: String) async -> Trouble? {
        guard agreed, reading == nil, let server = sync.server, !words.isEmpty, words.utf16.count <= Self.limit else { return .broken }
        guard sync.isOn else { return .signedOut }
        reading = subject
        let turn = turn
        defer { if turn == self.turn { reading = nil } }
        do {
            let answer = try await sync.asking { _, session in try await server.critique(words, about: subject.about, session) }
            guard turn == self.turn, isThere(subject.key) else { return nil }
            saved.critiques[subject.key] = Critique(words: words, text: answer.text, at: Clock.now, parts: answer.parts)
            save()
            return nil
        } catch let trouble as Trouble { return trouble
        } catch Server.Failure.refused { return .signedOut
        } catch Server.Failure.unreachable { return .offline
        } catch { return .broken }
    }

    func forget(_ subject: Subject) { saved.critiques[subject.key] = nil; save() }

    /// An answer goes with the trade or day it was about.
    func tidy() {
        // A book that couldn’t be read says nothing about what was deleted.
        guard !ledger.unread, !saved.critiques.isEmpty else { return }
        let left = saved.critiques.filter { isThere($0.key) }
        if left.count != saved.critiques.count { saved.critiques = left; save() }
    }

    private func isThere(_ key: String) -> Bool {
        ledger.book.trades.contains { Subject.trade($0.id).key == key || Subject.day($0.day).key == key }
            || ledger.book.closings.contains { Subject.day($0.day).key == key }
    }

    /// Takes back the yes, and deletes every answer.
    func erase() {
        turn += 1
        reading = nil
        saved = Saved()
        saveFailed = false
        try? FileManager.default.removeItem(at: file)
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(saved).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            saveFailed = false
        } catch { saveFailed = true }
    }
}

extension Server {
    /// Asks ThePit’s server, which holds the AI key. The app never has it.
    func critique(_ words: String, about: String, _ session: Session) async throws -> PitBoss.Answer {
        var request = URLRequest(url: URL(string: "functions/v1/pit-boss", relativeTo: address.appending(path: "/"))!.absoluteURL, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(["about": about, "words": words])
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(session.access)", forHTTPHeaderField: "Authorization")
        let data: Data, status: Int
        do { (data, status) = try await send(request) } catch { throw Failure.unreachable }
        switch status {
        case 200:
            guard let answer = try? JSONDecoder().decode(PitBoss.Answer.self, from: data), !answer.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { throw PitBoss.Trouble.broken }
            return answer
        case 401: throw Failure.refused
        case 429: throw PitBoss.Trouble.enough
        default: throw PitBoss.Trouble.broken
        }
    }
}
