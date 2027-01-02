import XCTest

@testable import ThePit

/// An iPhone that restarted and hasn't been unlocked lets the app start, but not read what it saved.
final class LaunchTests: XCTestCase {
    private var folder: URL!
    private var storage: SavedData { SavedData(probe: folder.appending(path: "readable")) }

    override func setUpWithError() throws {
        folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try setPermissions(0o755, on: folder)
        try FileManager.default.removeItem(at: folder)
    }

    private func setPermissions(_ permissions: Int, on file: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path)
    }

    func testFirstLaunchIsReadable() {
        XCTAssertTrue(storage.isReadable())
        XCTAssertTrue(storage.isReadable(), "It should still be readable the second time")
    }

    func testFileThatCannotBeOpenedMeansLocked() throws {
        XCTAssertTrue(storage.isReadable())
        try setPermissions(0o000, on: storage.probe)
        XCTAssertFalse(storage.isReadable())
    }

    func testFileThatCannotBeWrittenMeansLocked() throws {
        try setPermissions(0o555, on: folder)
        XCTAssertFalse(storage.isReadable())
    }

    @MainActor func testAppIsBuiltOnceAndOnlyAfterUnlocking() throws {
        XCTAssertTrue(storage.isReadable())
        try setPermissions(0o000, on: storage.probe)

        var timesBuilt = 0
        let launch = Launch(storage: storage, callTools: Calls.Tools.phone) { _ in
            timesBuilt += 1
            return Samples.pit(["-uitest"])
        }
        XCTAssertNil(launch.pit)

        try setPermissions(0o644, on: storage.probe)
        NotificationCenter.default.post(name: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil)
        XCTAssertNotNil(launch.pit)

        launch.buildIfReadable()
        XCTAssertEqual(timesBuilt, 1)
    }
}
