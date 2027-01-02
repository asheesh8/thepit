import AVFoundation
import ImageIO
import SwiftUI
import UIKit
import WebRTC

/// The voices and cameras of one call, over WebRTC: straight from phone to phone or browser.
@MainActor @Observable
final class Media: Sound {
    struct Picture: Identifiable, Equatable {
        let person: String
        let stream: String
        let track: RTCVideoTrack
        var isScreen: Bool
        var id: String { person + stream + track.trackId }
        static func == (a: Picture, b: Picture) -> Bool { a.id == b.id && a.isScreen == b.isScreen }
    }

    nonisolated(unsafe) private static let factory: RTCPeerConnectionFactory = {
        RTCInitializeSSL()
        return RTCPeerConnectionFactory(
            encoderFactory: RTCDefaultVideoEncoderFactory(),
            decoderFactory: RTCDefaultVideoDecoderFactory()
        )
    }()

    private(set) var pictures: [Picture] = []
    private(set) var mine: RTCVideoTrack?
    private(set) var front = true
    /// My own screen, going out.
    @ObservationIgnored private var screenTrack: RTCVideoTrack?
    @ObservationIgnored private var screenSource: RTCVideoSource?
    @ObservationIgnored private var screenStream = ""
    private static let painter = DispatchQueue(label: "screen")

    @ObservationIgnored var onScreens: (Set<String>) -> Void = { _ in }
    @ObservationIgnored private let config: RTCConfiguration
    @ObservationIgnored private let voice: RTCAudioTrack
    @ObservationIgnored private var camera: RTCCameraVideoCapturer?
    @ObservationIgnored private var links: [String: CallLink] = [:]
    @ObservationIgnored private var screens: [String: Set<String>] = [:]
    @ObservationIgnored private var tone: AVAudioPlayer?
    @ObservationIgnored private var stopped = false
    @ObservationIgnored private let stream = "pit-\(UUID().key)"

    init(routes: [Route]) {
        config = RTCConfiguration()
        config.iceServers = routes.map {
            RTCIceServer(urlStrings: $0.urls, username: $0.username, credential: $0.credential)
        }
        config.sdpSemantics = .unifiedPlan
        config.bundlePolicy = .maxBundle
        config.continualGatheringPolicy = .gatherContinually
        let session = RTCAudioSession.sharedInstance()
        // The phone decides when the microphone opens, so WebRTC waits to be told.
        session.useManualAudio = true
        session.isAudioEnabled = false
        let wanted = RTCAudioSessionConfiguration.webRTC()
        wanted.category = AVAudioSession.Category.playAndRecord.rawValue
        wanted.categoryOptions = [.allowBluetoothHFP]
        wanted.mode = AVAudioSession.Mode.voiceChat.rawValue
        RTCAudioSessionConfiguration.setWebRTC(wanted)
        session.lockForConfiguration()
        try? session.setConfiguration(wanted)
        session.unlockForConfiguration()
        voice = Self.factory.audioTrack(with: Self.factory.audioSource(with: nil), trackId: "voice-\(UUID().key)")
    }

    var muted = false { didSet { voice.isEnabled = !muted } }

    var loud = false { didSet { route() } }

    private func route() {
        UIDevice.current.isProximityMonitoringEnabled = !loud
        let session = RTCAudioSession.sharedInstance()
        session.lockForConfiguration()
        try? session.overrideOutputAudioPort(loud ? .speaker : .none)
        session.unlockForConfiguration()
    }

    func audio(_ on: Bool) {
        let session = RTCAudioSession.sharedInstance()
        if on {
            session.audioSessionDidActivate(AVAudioSession.sharedInstance())
        } else {
            session.audioSessionDidDeactivate(AVAudioSession.sharedInstance())
        }
        session.isAudioEnabled = on
        if on { route() }
    }

    /// The soft tone that says the other phone is ringing.
    func ringing(_ on: Bool) {
        guard on else {
            tone?.stop()
            tone = nil
            return
        }
        tone = try? AVAudioPlayer(data: Tone.ring)
        tone?.numberOfLoops = -1
        tone?.play()
    }

    func peer(_ id: String, _ news: @escaping @MainActor (PeerNews) -> Void) -> any Peer {
        let link = CallLink(id: id, media: self, news: news)
        link.connection = Self.factory.peerConnection(
            with: config,
            constraints: RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil),
            delegate: link
        )
        links[id] = link
        return link
    }

    fileprivate func bring(to connection: RTCPeerConnection) {
        let there = Set(connection.senders.compactMap { $0.track?.trackId })
        if !there.contains(voice.trackId) { connection.add(voice, streamIds: [stream]) }
        if let mine, !there.contains(mine.trackId) { connection.add(mine, streamIds: [stream]) }
        if let screenTrack, !there.contains(screenTrack.trackId) {
            connection.add(screenTrack, streamIds: [screenStream])
        }
    }

    // MARK: My screen

    func share(_ on: Bool) -> String {
        if on {
            screenStream = "screen-\(UUID().key)"
            let source = Self.factory.videoSource(forScreenCast: true)
            screenSource = source
            screenTrack = Self.factory.videoTrack(with: source, trackId: screenStream)
            for link in links.values { link.bring() }
        } else if let track = screenTrack {
            for link in links.values {
                for sender in link.connection.senders where sender.track?.trackId == track.trackId {
                    link.connection.removeTrack(sender)
                }
            }
            screenTrack = nil
            screenSource = nil
        }
        return screenStream
    }

    /// One picture of my screen, as a JPEG.
    func take(screen data: Data) {
        guard let source = screenSource else { return }
        Self.painter.async {
            guard let file = CGImageSourceCreateWithData(data as CFData, nil),
                let image = CGImageSourceCreateImageAtIndex(file, 0, nil), let buffer = Self.paint(image)
            else { return }
            let now = Int64(ProcessInfo.processInfo.systemUptime * 1_000_000_000)
            source.capturer(
                RTCVideoCapturer(delegate: source),
                didCapture: RTCVideoFrame(
                    buffer: RTCCVPixelBuffer(pixelBuffer: buffer),
                    rotation: ._0,
                    timeStampNs: now
                )
            )
        }
    }

    nonisolated private static func paint(_ image: CGImage) -> CVPixelBuffer? {
        // Video wants even sides.
        let width = image.width & ~1, height = image.height & ~1
        var made: CVPixelBuffer?
        CVPixelBufferCreate(
            nil,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            [kCVPixelBufferIOSurfacePropertiesKey: [:], kCVPixelBufferMetalCompatibilityKey: true] as CFDictionary,
            &made
        )
        guard let buffer = made else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        )?
        .draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }

    // MARK: Cameras

    func show(_ on: Bool) -> Bool {
        guard on else {
            camera?.stopCapture()
            mine?.isEnabled = false
            return true
        }
        guard let device = Self.device(front: front) else { return false }
        if mine == nil {
            let source = Self.factory.videoSource()
            camera = RTCCameraVideoCapturer(delegate: source)
            mine = Self.factory.videoTrack(with: source, trackId: "camera-\(UUID().key)")
        }
        mine?.isEnabled = true
        start(device)
        for link in links.values { link.bring() }
        return true
    }

    func turnAround() {
        guard let device = Self.device(front: !front) else { return }
        front.toggle()
        start(device)
    }

    private static func device(front: Bool) -> AVCaptureDevice? {
        let all = RTCCameraVideoCapturer.captureDevices()
        return all.first { $0.position == (front ? .front : .back) } ?? all.first
    }

    /// The smallest picture that still looks sharp on a phone, so a call doesn't eat the trader's data.
    private func start(_ device: AVCaptureDevice) {
        let formats = RTCCameraVideoCapturer.supportedFormats(for: device)
        func width(_ format: AVCaptureDevice.Format) -> Int32 {
            CMVideoFormatDescriptionGetDimensions(format.formatDescription).width
        }
        guard let format = formats.filter({ width($0) >= 640 }).min(by: { width($0) < width($1) }) ?? formats.last
        else { return }
        // Keeps my camera on in the small window while I'm in another app, where the iPhone allows it.
        if let session = camera?.captureSession, session.isMultitaskingCameraAccessSupported {
            session.isMultitaskingCameraAccessEnabled = true
        }
        camera?.startCapture(with: device, format: format, fps: 24)
    }

    #if DEBUG
    /// Something to look at where there's no camera.
    func pretend(_ picture: UIImage, mine isMine: Bool, screen: Bool = false, by person: String = "them") {
        guard let image = picture.cgImage else { return }
        let source = Self.factory.videoSource(), track = Self.factory.videoTrack(with: source, trackId: UUID().key),
            capturer = RTCVideoCapturer(delegate: source)
        guard let buffer = Self.paint(image) else { return }
        if isMine {
            mine = track
        } else {
            pictures.append(Picture(person: person, stream: track.trackId, track: track, isScreen: screen))
        }
        Task { [weak self] in
            while self?.stopped == false {
                let now = Int64(ProcessInfo.processInfo.systemUptime * 1_000_000_000)
                source.capturer(
                    capturer,
                    didCapture: RTCVideoFrame(
                        buffer: RTCCVPixelBuffer(pixelBuffer: buffer),
                        rotation: ._0,
                        timeStampNs: now
                    )
                )
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }
    /// What has arrived from someone: WebRTC's own count.
    func count(_ id: String, _ kind: String, _ what: String) async -> Int {
        guard let connection = links[id]?.connection else { return 0 }
        let report = await connection.statistics()
        return report.statistics.values.filter { $0.type == "inbound-rtp" && $0.values["kind"] as? String == kind }
            .compactMap { ($0.values[what] as? NSNumber)?.intValue }.reduce(0, +)
    }
    #endif

    // MARK: Everyone else

    fileprivate func arrived(_ person: String, _ track: RTCVideoTrack, in stream: String) {
        let picture = Picture(
            person: person,
            stream: stream,
            track: track,
            isScreen: screens[person]?.contains(stream) == true
        )
        pictures = pictures.filter { $0.id != picture.id } + [picture]
    }

    fileprivate func went(_ person: String, track: String) {
        pictures.removeAll { $0.person == person && $0.track.trackId == track }
    }

    func screen(_ id: String, _ stream: String, _ on: Bool) {
        if on { screens[id, default: []].insert(stream) } else { screens[id]?.remove(stream) }
        if on {
            pictures = pictures.map {
                var new = $0
                if new.person == id, new.stream == stream { new.isScreen = true }
                return new
            }
        } else {
            pictures.removeAll { $0.person == id && $0.stream == stream }
        }
        onScreens(Set(screens.filter { !$0.value.isEmpty }.keys))
    }

    func forget(_ id: String) {
        links[id] = nil
        screens[id] = nil
        pictures.removeAll { $0.person == id }
        onScreens(Set(screens.filter { !$0.value.isEmpty }.keys))
    }

    func stop() {
        stopped = true
        ringing(false)
        camera?.stopCapture()
        camera = nil
        mine = nil
        screenTrack = nil
        screenSource = nil
        pictures = []
        links = [:]
        UIDevice.current.isProximityMonitoringEnabled = false
        RTCAudioSession.sharedInstance().isAudioEnabled = false
    }
}

/// One person's connection. WebRTC speaks from its own threads, so everything hops to the main one.
final class CallLink: NSObject, Peer, RTCPeerConnectionDelegate, @unchecked Sendable {
    private let id: String
    private weak var media: Media?
    private let news: @MainActor (PeerNews) -> Void
    @MainActor fileprivate(set) var connection: RTCPeerConnection!
    @MainActor private(set) var state = PeerState.connecting

    fileprivate init(id: String, media: Media, news: @escaping @MainActor (PeerNews) -> Void) {
        self.id = id
        self.media = media
        self.news = news
    }

    private static let plain = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)

    @MainActor var settled: Bool { connection.signalingState == .stable }

    @MainActor func offer() async throws -> Signal.Session {
        let offer = try await connection.offer(for: Self.plain)
        try await connection.setLocalDescription(offer)
        return .init(type: "offer", sdp: offer.sdp)
    }

    @MainActor func answer() async throws -> Signal.Session {
        let answer = try await connection.answer(for: Self.plain)
        try await connection.setLocalDescription(answer)
        return .init(type: "answer", sdp: answer.sdp)
    }

    @MainActor func take(_ session: Signal.Session) async throws {
        if session.type == "offer", connection.signalingState == .haveLocalOffer {
            try await connection.setLocalDescription(RTCSessionDescription(type: .rollback, sdp: ""))
        }
        try await connection.setRemoteDescription(
            RTCSessionDescription(type: session.type == "offer" ? .offer : .answer, sdp: session.sdp)
        )
    }

    @MainActor func add(_ ice: Signal.Ice) async throws {
        try await connection.add(RTCIceCandidate(sdp: ice.candidate, sdpMLineIndex: ice.line, sdpMid: ice.mid))
    }

    @MainActor func bring() { media?.bring(to: connection) }
    @MainActor func restart() { connection.restartIce() }
    @MainActor func close() {
        state = .closed
        connection.delegate = nil
        connection.close()
    }

    private func say(_ work: @escaping @MainActor (CallLink) -> Void) {
        Task { @MainActor in if self.state != .closed { work(self) } }
    }

    func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) { say { $0.news(.wantsOffer) } }

    func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {
        let ice = Signal.Ice(candidate: candidate.sdp, mid: candidate.sdpMid, line: candidate.sdpMLineIndex)
        say { $0.news(.ice(ice)) }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCPeerConnectionState) {
        say { link in
            switch newState {
            case .connected: link.state = .connected
            case .failed: link.state = .lost
            case .closed: return
            default: link.state = .connecting
            }
            link.news(.state(link.state))
        }
    }

    func peerConnection(
        _ peerConnection: RTCPeerConnection,
        didAdd rtpReceiver: RTCRtpReceiver,
        streams mediaStreams: [RTCMediaStream]
    ) {
        guard let track = rtpReceiver.track as? RTCVideoTrack else { return }
        let stream = mediaStreams.first?.streamId ?? ""
        say { $0.media?.arrived($0.id, track, in: stream) }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove rtpReceiver: RTCRtpReceiver) {
        guard let track = rtpReceiver.track?.trackId else { return }
        say { $0.media?.went($0.id, track: track) }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {}
}

/// A camera or a shared screen, drawn as it arrives.
struct Video: UIViewRepresentable {
    let track: RTCVideoTrack
    /// A shared chart is shown whole. A face fills the space.
    var whole = false
    /// Told how wide the picture is for its height, now and when that changes.
    var onShape: (Double) -> Void = { _ in }

    func makeUIView(context: Context) -> RTCMTLVideoView {
        let view = RTCMTLVideoView()
        view.videoContentMode = whole ? .scaleAspectFit : .scaleAspectFill
        view.clipsToBounds = true
        view.delegate = context.coordinator
        context.coordinator.onShape = onShape
        context.coordinator.track = track
        track.add(view)
        return view
    }

    func updateUIView(_ view: RTCMTLVideoView, context: Context) {
        view.videoContentMode = whole ? .scaleAspectFit : .scaleAspectFill
        guard context.coordinator.track !== track else { return }
        context.coordinator.track?.remove(view)
        context.coordinator.track = track
        track.add(view)
    }

    static func dismantleUIView(_ view: RTCMTLVideoView, coordinator: Held) { coordinator.track?.remove(view) }
    func makeCoordinator() -> Held { Held() }
    final class Held: NSObject, RTCVideoViewDelegate {
        var track: RTCVideoTrack?
        var onShape: (Double) -> Void = { _ in }
        func videoView(_ videoView: any RTCVideoRenderer, didChangeVideoSize size: CGSize) {
            guard size.width > 0, size.height > 0 else { return }
            DispatchQueue.main.async { [onShape] in onShape(size.width / size.height) }
        }
    }
}

/// Two quiet notes, a second long, then three seconds of nothing.
enum Tone {
    static let ring: Data = {
        let rate = 8000, seconds = 4
        var samples = [Int16](repeating: 0, count: rate * seconds)
        for i in 0..<rate {
            let t = Double(i) / Double(rate), edge = min(1, min(t, 1 - t) * 20)
            samples[i] = Int16((sin(2 * .pi * 440 * t) + sin(2 * .pi * 480 * t)) * 2600 * edge)
        }
        func bytes<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
        let size = samples.count * 2
        var wav = Data("RIFF".utf8) + bytes(UInt32(36 + size)) + Data("WAVEfmt ".utf8)
        wav +=
            bytes(UInt32(16)) + bytes(UInt16(1)) + bytes(UInt16(1)) + bytes(UInt32(rate)) + bytes(UInt32(rate * 2))
            + bytes(UInt16(2)) + bytes(UInt16(16))
        wav += Data("data".utf8) + bytes(UInt32(size))
        for sample in samples { wav += bytes(sample) }
        return wav
    }()
}
