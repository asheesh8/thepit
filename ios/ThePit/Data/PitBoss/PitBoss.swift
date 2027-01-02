import Foundation
import Observation

/// A blunt read of one trade or one closed day, by an AI. It gets only the words the trader has seen and sent.
/// What it answers is kept on this iPhone and is never synced.
@MainActor @Observable
final class PitBoss {
    /// Why no answer came back.
    enum Trouble: Error, Equatable {
        case signedOut
        case offline
        /// The server allows a number of answers a day, for each trader and for everyone together.
        case doneForToday
        case cannotAnswer
    }

    private struct Saved: Codable, Equatable {
        /// When the trader agreed to send words to the AI. Nil until then, and nothing is sent.
        var agreedAt: Date?
        /// By the subject's key.
        var critiques: [String: Critique] = [:]
    }

    /// The most the server reads at once, counted the way the server counts.
    static let characterLimit = 3000
    nonisolated static var defaultFile: URL { URL.applicationSupportDirectory.appending(path: "pit-boss.json") }

    private var saved = Saved()
    private(set) var subjectBeingRead: Subject?
    /// An answer didn't reach the phone's storage. It is shown, and lost when the app closes.
    private(set) var saveFailed = false
    /// The file is there but couldn't be opened. Saving now would write over it.
    @ObservationIgnored private var isLocked = false
    /// Goes up when everything is deleted, so an answer that was on its way is thrown out.
    @ObservationIgnored private var timesErased = 0
    @ObservationIgnored private let file: URL
    @ObservationIgnored private let sync: Sync
    @ObservationIgnored private let ledger: Ledger

    init(file: URL = PitBoss.defaultFile, sync: Sync, ledger: Ledger) {
        self.file = file
        self.sync = sync
        self.ledger = ledger
        load()
        forgetDeletedSubjects()
    }

    var hasAgreed: Bool { saved.agreedAt != nil }
    var critiques: [String: Critique] { saved.critiques }

    func critique(of subject: Subject) -> Critique? { saved.critiques[subject.key] }

    func agree() {
        guard !hasAgreed else { return }
        saved.agreedAt = Clock.now
        save()
    }

    /// Sends the words and keeps the answer. Returns what went wrong, or nil.
    /// Nothing leaves the phone before the trader has agreed.
    @MainActor
    func ask(about subject: Subject, words: String) async -> Trouble? {
        let canBeRead = !words.isEmpty && words.utf16.count <= Self.characterLimit
        guard hasAgreed, canBeRead, subjectBeingRead == nil, let server = sync.server else { return .cannotAnswer }
        guard sync.isOn else { return .signedOut }

        let timesErasedBefore = timesErased
        subjectBeingRead = subject
        defer {
            // After an erase, this may already belong to a newer question.
            if timesErased == timesErasedBefore { subjectBeingRead = nil }
        }

        do {
            let answer = try await sync.asking { _, session in
                try await server.askPitBoss(about: subject.kind, words: words, session: session)
            }
            let isStillWanted = timesErased == timesErasedBefore && stillExists(subject.key)
            guard isStillWanted else { return nil }
            keep(answer, to: words, about: subject)
            return nil
        } catch let trouble as Trouble {
            return trouble
        } catch Server.Failure.refused {
            return .signedOut
        } catch Server.Failure.unreachable {
            return .offline
        } catch {
            return .cannotAnswer
        }
    }

    func forget(_ subject: Subject) {
        saved.critiques[subject.key] = nil
        save()
    }

    /// Deletes the answers about trades and days the trader has deleted.
    func forgetDeletedSubjects() {
        // A journal that couldn't be read says nothing about what was deleted.
        guard !ledger.hasNoReadableBook else { return }
        let remaining = saved.critiques.filter { stillExists($0.key) }
        guard remaining.count != saved.critiques.count else { return }
        saved.critiques = remaining
        save()
    }

    /// Takes back the yes, and deletes every answer.
    func erase() {
        timesErased += 1
        subjectBeingRead = nil
        saved = Saved()
        saveFailed = false
        isLocked = false
        // Most often there is no file yet, and that is fine.
        try? FileManager.default.removeItem(at: file)
    }

    /// An iPhone that restarted keeps files locked until it is unlocked once. This tries again after that.
    func openIfLocked() {
        guard isLocked else { return }
        load()
        forgetDeletedSubjects()
    }

    private func keep(_ answer: Answer, to words: String, about subject: Subject) {
        saved.critiques[subject.key] = Critique(
            words: words,
            text: answer.text,
            answeredAt: Clock.now,
            parts: answer.parts
        )
        save()
    }

    private func stillExists(_ key: String) -> Bool {
        let hasTrade = ledger.book.trades.contains { trade in
            Subject.trade(trade.id).key == key || Subject.day(trade.day).key == key
        }
        let hasClosedDay = ledger.book.closings.contains { Subject.day($0.day).key == key }
        return hasTrade || hasClosedDay
    }

    private func load() {
        isLocked = false
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            return  // Never asked yet.
        } catch {
            isLocked = true
            return
        }
        // A file that can't be understood costs the trader old answers, never their journal. So it starts over,
        // and asks for the yes again.
        saved = (try? JSONDecoder().decode(Saved.self, from: data)) ?? Saved()
    }

    private func save() {
        guard !isLocked else {
            saveFailed = true
            return
        }
        do {
            let folder = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(saved)
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }
}
