import Foundation
import WebRTC

/// One person's connection. WebRTC speaks from its own threads, so everything hops to the main one.
final class CallLink: NSObject, Peer, RTCPeerConnectionDelegate, @unchecked Sendable {
    private let id: String
    private weak var media: Media?
    private let news: @MainActor (PeerNews) -> Void
    /// Set once by `Media`, right after this is made.
    @MainActor var connection: RTCPeerConnection!
    @MainActor private(set) var state = PeerState.connecting

    init(id: String, media: Media, news: @escaping @MainActor (PeerNews) -> Void) {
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
