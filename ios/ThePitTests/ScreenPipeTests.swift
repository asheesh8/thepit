import XCTest
@testable import ThePit

/// The way pictures of the screen get from the recorder to the app.
@MainActor final class ScreenPipeTests: XCTestCase {
    private let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    override func tearDown() { try? FileManager.default.removeItem(at: file) }

    func testTheNewestPictureArrives() {
        let recorder = ScreenPipe(file)!, app = ScreenPipe(file)!
        recorder.clear()
        XCTAssertNil(app.take())
        for i in 1...5 { recorder.put(Data(repeating: UInt8(i), count: 1_000 * i)) }
        XCTAssertEqual(app.take(), Data(repeating: 5, count: 5_000))
        recorder.put(Data(count: 3_000_000))
        XCTAssertEqual(app.take()?.count, 5_000, "A picture that's too big is left out")
        recorder.clear()
        XCTAssertNil(app.take())
    }

    func testWordsAreHeard() async {
        let heard = expectation(description: "heard")
        let ear = ScreenPipe.Listener(.over) { heard.fulfill() }
        ScreenPipe.say(.over)
        await fulfillment(of: [heard], timeout: 5)
        _ = ear
    }
}
