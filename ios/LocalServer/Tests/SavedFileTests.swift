import Foundation
import Testing

@testable import ThePit

struct SavedFileTests {
    private let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/ledger.json")
    private var hidden: URL { url.appendingPathExtension("hidden") }

    /// A folder where the file should be can't be read as a file, whoever runs the test.
    private func lock() throws {
        try FileManager.default.moveItem(at: url, to: hidden)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    }

    private func unlock() throws {
        try FileManager.default.removeItem(at: url)
        try FileManager.default.moveItem(at: hidden, to: url)
    }

    @Test func aFirstLaunchFindsNothingAndCanSave() throws {
        let file = SavedFile(url)
        #expect(file.read() == nil)
        #expect(!file.isLocked)
        try file.write(Data("first".utf8))
        #expect(SavedFile(url).read() == Data("first".utf8))
    }

    @Test func aLockedFileIsNeverWrittenOver() throws {
        try SavedFile(url).write(Data("the real journal".utf8))
        try lock()
        let file = SavedFile(url)
        #expect(file.read() == nil)
        #expect(file.isLocked)

        // Unlocking alone isn't enough. What the store holds is still the emptiness from before.
        try unlock()
        #expect(throws: SavedFile.Problem.locked) { try file.write(Data("empty".utf8)) }
        #expect(SavedFile(url).read() == Data("the real journal".utf8))
    }

    @Test func aFileCanBeSavedAgainOnceItWasRead() throws {
        try SavedFile(url).write(Data("old".utf8))
        try lock()
        let file = SavedFile(url)
        _ = file.read()
        try unlock()

        #expect(file.read() == Data("old".utf8))
        try file.write(Data("new".utf8))
        #expect(SavedFile(url).read() == Data("new".utf8))
    }

    @Test func erasingAlsoTakesTheCopiesSetAsideAndNothingElse() throws {
        let file = SavedFile(url)
        try file.write(Data("from a newer version".utf8))
        file.setAside()
        let folder = url.deletingLastPathComponent()
        let other = folder.appending(path: "ledger-charts")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 3)

        file.erase()
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["ledger-charts"])
    }
}
