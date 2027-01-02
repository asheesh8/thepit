import ReplayKit
import SwiftUI

/// Passes my screen from the iPhone's recorder into the call. The recorder runs on its own, so it can outlive a call
/// and is then told to stop.
@MainActor final class ScreenShare {
    private let calls: Calls
    private let pipe: ScreenPipe?
    private var ears: [ScreenPipe.Listener] = []
    private var stopping: Date?

    var isPossible: Bool { pipe != nil }

    init(calls: Calls, file: URL? = ScreenPipe.file) {
        self.calls = calls
        pipe = file.flatMap { ScreenPipe($0) }
        guard let pipe else { return }
        // Anything left from a recorder the iPhone closed before it could tidy up.
        pipe.clear()
        ears = [
            ScreenPipe.Listener(.frame) { [weak self] in MainActor.assumeIsolated { self?.look() } },
            ScreenPipe.Listener(.over) { [weak self] in MainActor.assumeIsolated { self?.over() } },
        ]
    }

    private func look() {
        // Pictures that were already on their way when I stopped.
        if let stopping, Date.now.timeIntervalSince(stopping) < 3 { return }
        stopping = nil
        guard calls.share(true) else {
            ScreenPipe.say(.stop)
            stopping = .now
            return
        }
        if let picture = pipe?.take() { (calls.sound as? Media)?.take(screen: picture) }
    }

    private func over() {
        calls.share(false)
        pipe?.clear()
    }

    func stop() {
        stopping = .now
        calls.share(false)
        ScreenPipe.say(.stop)
        pipe?.clear()
    }
}

/// Apple's own button for sharing the whole screen. It's the only way in, so it sits unseen behind ours and is pressed
/// by it.
struct BroadcastButton: UIViewRepresentable {
    /// Changes when it should be pressed.
    let press: Int

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let view = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        view.preferredExtension = (Bundle.main.bundleIdentifier ?? "") + ".screen"
        view.showsMicrophoneButton = false
        view.alpha = 0.02
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ view: RPSystemBroadcastPickerView, context: Context) {
        guard context.coordinator.pressed != press else { return }
        context.coordinator.pressed = press
        view.subviews.compactMap { $0 as? UIButton }.first?.sendActions(for: .touchUpInside)
    }

    func makeCoordinator() -> Pressed { Pressed(press) }
    final class Pressed {
        var pressed: Int
        init(_ pressed: Int) { self.pressed = pressed }
    }
}
