import Foundation
import Testing

@testable import ThePit

/// The strategies file when it is there but can't be opened, as on an iPhone that restarted and wasn't unlocked.
@MainActor struct PlaybookFileTests {
    private let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/playbook.json")
    private var hidden: URL { file.appendingPathExtension("hidden") }

    /// A folder where the file should be can't be read as a file, whoever runs the test.
    private func lock() throws {
        try FileManager.default.moveItem(at: file, to: hidden)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
    }

    private func unlock() throws {
        try FileManager.default.removeItem(at: file)
        try FileManager.default.moveItem(at: hidden, to: file)
    }

    @Test func aLockedFileIsNotSavedOver() throws {
        Playbook(file: file).put(Strategy(name: "London sweep"))
        try lock()
        let playbook = Playbook(file: file)
        #expect(playbook.isLocked)

        playbook.put(Strategy(name: "Gap"))
        try unlock()

        #expect(playbook.saveFailed, "the trader hears that it wasn't saved")
        #expect(Playbook(file: file).book.strategies.map(\.name) == ["London sweep"])
    }

    @Test func aFirstLaunchIsNotLocked() {
        let playbook = Playbook(file: file)
        #expect(!playbook.isLocked)
        playbook.put(Strategy(name: "Gap"))
        #expect(Playbook(file: file).book.strategies.count == 1)
    }
}
