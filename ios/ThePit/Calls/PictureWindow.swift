import AVKit
import SwiftUI
import WebRTC

/// The small window that keeps a face or a shared chart in sight while I'm in another app.
@MainActor final class PictureWindow: NSObject, AVPictureInPictureControllerDelegate {
    /// Made for the first picture of a call, because the app itself is made before iOS is ready for views.
    private lazy var content = AVPictureInPictureVideoCallViewController()
    private lazy var frames = FrameView()
    private var controller: AVPictureInPictureController?
    private var track: RTCVideoTrack?
    private weak var anchor: UIView?

    /// Where the window grows from. It has to be a view that's on the screen.
    func stand(on view: UIView) {
        guard anchor !== view else { return }
        anchor = view
        if track != nil { open() }
    }

    func follow(_ new: RTCVideoTrack?) {
        guard track !== new else { return }
        track?.remove(frames)
        track = new
        guard let new else {
            controller?.stopPictureInPicture()
            controller = nil
            return
        }
        new.add(frames)
        if controller == nil { open() }
    }

    private func open() {
        guard AVPictureInPictureController.isPictureInPictureSupported(), let anchor else { return }
        frames.onSize = { [weak self] in self?.content.preferredContentSize = $0 }
        frames.frame = content.view.bounds
        frames.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        content.view.addSubview(frames)
        controller = AVPictureInPictureController(
            contentSource: .init(activeVideoCallSourceView: anchor, contentViewController: content)
        )
        controller?.canStartPictureInPictureAutomaticallyFromInline = true
        controller?.delegate = self
    }

    /// Frames are only drawn while there's a window to see them in.
    func away(_ away: Bool) {
        guard track != nil else { return }
        frames.isWanted = away || controller?.isPictureInPictureActive == true
    }
    nonisolated func pictureInPictureControllerWillStartPictureInPicture(_ controller: AVPictureInPictureController) {
        MainActor.assumeIsolated { frames.isWanted = true }
    }
    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        MainActor.assumeIsolated { frames.isWanted = false }
    }
}

/// Draws a call's video in a way the iPhone still shows when the app isn't in front.
private final class FrameView: UIView, RTCVideoRenderer, @unchecked Sendable {
    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    private var screen: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }
    private let queue = DispatchQueue(label: "picture window")
    /// Only used on the queue above.
    private nonisolated(unsafe) var pool: CVPixelBufferPool?
    private nonisolated(unsafe) var poolSize = CGSize.zero
    private var turn = RTCVideoRotation._0
    var onSize: (CGSize) -> Void = { _ in }
    nonisolated(unsafe) var isWanted = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        screen.videoGravity = .resizeAspect
    }
    required init?(coder: NSCoder) { fatalError("Not made from a file") }

    nonisolated func setSize(_ size: CGSize) { DispatchQueue.main.async { if size.width > 0 { self.onSize(size) } } }

    nonisolated func renderFrame(_ frame: RTCVideoFrame?) {
        guard isWanted, let frame else { return }
        queue.async { [self] in
            guard let pixels = (frame.buffer as? RTCCVPixelBuffer)?.pixelBuffer ?? copy(frame.buffer.toI420()) else {
                return
            }
            var format: CMVideoFormatDescription?
            CMVideoFormatDescriptionCreateForImageBuffer(
                allocator: nil,
                imageBuffer: pixels,
                formatDescriptionOut: &format
            )
            guard let format else { return }
            var timing = CMSampleTimingInfo(
                duration: .invalid,
                presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
                decodeTimeStamp: .invalid
            )
            var sample: CMSampleBuffer?
            CMSampleBufferCreateReadyWithImageBuffer(
                allocator: nil,
                imageBuffer: pixels,
                formatDescription: format,
                sampleTiming: &timing,
                sampleBufferOut: &sample
            )
            guard let sample else { return }
            if let all = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true)
                as? [NSMutableDictionary]
            {
                all.first?[kCMSampleAttachmentKey_DisplayImmediately] = true
            }
            let turn = frame.rotation
            DispatchQueue.main.async {
                if self.turn != turn {
                    self.turn = turn
                    self.setNeedsLayout()
                }
                if self.screen.status == .failed { self.screen.flush() }
                self.screen.enqueue(sample)
            }
        }
    }

    /// A phone's camera sends its pictures lying on their side, with a note saying how to turn them.
    override func layoutSubviews() {
        super.layoutSubviews()
        let angle = CGFloat(turn.rawValue) * .pi / 180
        let sideways = turn == ._90 || turn == ._270
        transform = CGAffineTransform(rotationAngle: angle)
        if let parent = superview?.bounds {
            bounds.size = sideways ? CGSize(width: parent.height, height: parent.width) : parent.size
            center = CGPoint(x: parent.midX, y: parent.midY)
        }
    }

    /// Browsers often send a kind of video the iPhone decodes into separate colour sheets. This puts them together.
    private nonisolated func copy(_ from: any RTCI420BufferProtocol) -> CVPixelBuffer? {
        let width = Int(from.width)
        let height = Int(from.height)
        let size = CGSize(width: width, height: height)
        if pool == nil || poolSize != size {
            poolSize = size
            pool = nil
            CVPixelBufferPoolCreate(
                nil,
                nil,
                [
                    kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                    kCVPixelBufferWidthKey: width, kCVPixelBufferHeightKey: height,
                    kCVPixelBufferIOSurfacePropertiesKey: [:],
                ] as CFDictionary,
                &pool
            )
        }
        var made: CVPixelBuffer?
        guard let pool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess, let made else {
            return nil
        }
        CVPixelBufferLockBaseAddress(made, [])
        defer { CVPixelBufferUnlockBaseAddress(made, []) }
        guard let light = CVPixelBufferGetBaseAddressOfPlane(made, 0)?.assumingMemoryBound(to: UInt8.self),
            let colour = CVPixelBufferGetBaseAddressOfPlane(made, 1)?.assumingMemoryBound(to: UInt8.self)
        else { return nil }
        let lightRow = CVPixelBufferGetBytesPerRowOfPlane(made, 0)
        let colourRow = CVPixelBufferGetBytesPerRowOfPlane(made, 1)
        for y in 0..<height { (light + y * lightRow).update(from: from.dataY + y * Int(from.strideY), count: width) }
        for y in 0..<height / 2 {
            let row = colour + y * colourRow
            let u = from.dataU + y * Int(from.strideU)
            let v = from.dataV + y * Int(from.strideV)
            for x in 0..<width / 2 {
                row[2 * x] = u[x]
                row[2 * x + 1] = v[x]
            }
        }
        return made
    }
}

/// Put behind everything, so the small window has somewhere to come from.
struct PictureAnchor: UIViewRepresentable {
    let window: PictureWindow
    let track: RTCVideoTrack?
    let away: Bool
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {
        window.stand(on: view)
        window.follow(track)
        window.away(away)
    }
}
