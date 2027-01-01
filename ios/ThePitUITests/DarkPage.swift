import XCTest

extension XCUIApplication {
    /// Waits for the page to be dark, by looking at one point of bare page just inside the left edge.
    ///
    /// A simulator can take some seconds to turn dark after a test asks for it. A picture taken before that looks
    /// like a fault in the app, so every test at night waits for this first.
    func becomesDark(within seconds: Double = 10) -> Bool {
        let deadline = Date.now.addingTimeInterval(seconds)
        repeat {
            if let brightness = brightnessNearLeftEdge(), brightness < 64 { return true }
            Thread.sleep(forTimeInterval: 0.5)
        } while Date.now < deadline
        return false
    }

    /// From 0 for black to 255 for white.
    private func brightnessNearLeftEdge() -> UInt8? {
        let point = CGRect(x: 4, y: 400, width: 1, height: 1)
        guard let image = screenshot().image.cgImage?.cropping(to: point) else { return nil }
        var pixel = [UInt8](repeating: 255, count: 4)
        pixel.withUnsafeMutableBytes { bytes in
            let canvas = CGContext(
                data: bytes.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            canvas?.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return pixel[0]
    }
}
