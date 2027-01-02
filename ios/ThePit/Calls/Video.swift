import SwiftUI
import UIKit
import WebRTC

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
