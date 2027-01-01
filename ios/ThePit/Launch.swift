import Observation
import SwiftUI

/// Builds the app once the iPhone lets it read what the trader saved.
///
/// A call can start the app on an iPhone that restarted and hasn't been unlocked yet. Everything saved looks empty
/// then, so building the app would show an empty journal, forget the trader's choices and sign them out.
@MainActor @Observable
final class Launch {
    /// Nil until the iPhone has been unlocked once since it restarted.
    private(set) var pit: Pit?

    @ObservationIgnored private let storage: SavedData
    /// Made even while nothing can be read: Apple stops an app that is woken for a call and doesn't ring.
    /// Nil when there is no server, because then nobody can call.
    @ObservationIgnored private let callTools: Calls.Tools?
    @ObservationIgnored private let makePit: (Calls.Tools?) -> Pit
    @ObservationIgnored private var unlockObserver: (any NSObjectProtocol)?

    init(storage: SavedData = SavedData(), callTools: Calls.Tools?, makePit: @escaping (Calls.Tools?) -> Pit) {
        self.storage = storage
        self.callTools = callTools
        self.makePit = makePit
        buildIfReadable()
        guard pit == nil else { return }

        (callTools?.bell as? PhoneBell)?.reach(true)
        unlockObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.protectedDataDidBecomeAvailableNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.buildIfReadable() }
        }
    }

    /// Safe to call again. Only the first time that works counts.
    func buildIfReadable() {
        guard pit == nil, storage.isReadable() else { return }
        pit = makePit(callTools)
        if let unlockObserver {
            NotificationCenter.default.removeObserver(unlockObserver)
        }
        unlockObserver = nil
    }
}

/// Tells whether the iPhone has been unlocked since it restarted.
///
/// `UIApplication.isProtectedDataAvailable` is no use here: it is also false on a phone that is simply locked,
/// where our files can be read and a call should be answered. So this tries a small file with the same protection
/// as the journal.
struct SavedData {
    var probe = URL.applicationSupportDirectory.appending(path: "readable")

    func isReadable() -> Bool {
        do {
            _ = try Data(contentsOf: probe)
            return true
        } catch CocoaError.fileReadNoSuchFile {
            return canWriteProbe()
        } catch CocoaError.fileReadNoPermission {
            return false
        } catch {
            // Some other trouble with this one file. That shouldn't keep a trader out of their journal.
            return true
        }
    }

    /// The first launch of a version that has this file.
    private func canWriteProbe() -> Bool {
        do {
            let folder = probe.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("yes".utf8).write(to: probe, options: .completeFileProtectionUntilFirstUserAuthentication)
            return true
        } catch CocoaError.fileWriteNoPermission {
            return false
        } catch {
            // A full iPhone, for example. The journal can still be read.
            return true
        }
    }
}
