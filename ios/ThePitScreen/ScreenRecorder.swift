import CoreImage
import ReplayKit

/// Runs beside the app while the trader shares the whole screen, so a chart in another app can be seen too.
/// The iPhone gives it little memory, so pictures are made small before they're passed on.
final class ScreenRecorder: RPBroadcastSampleHandler {
    private let pipe = ScreenPipe.file.flatMap { ScreenPipe($0) }
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var last = 0.0
    private var stop: ScreenPipe.Listener?

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        pipe?.clear()
        stop = ScreenPipe.Listener(.stop) { [weak self] in
            self?.pipe?.clear(closing: true)
            ScreenPipe.say(.over)
            // The only way for the app to end it. The iPhone shows these words in a small alert.
            self?.finishBroadcastWithError(
                NSError(
                    domain: "ThePit",
                    code: 0,
                    userInfo: [NSLocalizedFailureReasonErrorKey: "My screen isn’t shared any more."]
                )
            )
        }
    }

    override func broadcastFinished() {
        pipe?.clear(closing: true)
        ScreenPipe.say(.over)
    }

    override func processSampleBuffer(_ sample: CMSampleBuffer, with type: RPSampleBufferType) {
        // Ten a second is plenty for a chart.
        let now = ProcessInfo.processInfo.systemUptime
        guard type == .video, now - last >= 0.1, let pipe, let pixels = CMSampleBufferGetImageBuffer(sample) else {
            return
        }
        last = now
        autoreleasepool {
            var image = CIImage(cvPixelBuffer: pixels)
            if let way = CMGetAttachment(sample, key: RPVideoSampleOrientationKey as CFString, attachmentModeOut: nil)
                as? NSNumber, let way = CGImagePropertyOrientation(rawValue: way.uint32Value)
            {
                image = image.oriented(way)
            }
            let scale = min(1, 1280 / max(image.extent.width, image.extent.height))
            image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            guard
                let data = context.jpegRepresentation(
                    of: image,
                    colorSpace: CGColorSpaceCreateDeviceRGB(),
                    options: [
                        CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.6
                    ]
                )
            else { return }
            pipe.put(data)
            ScreenPipe.say(.frame)
        }
    }
}
