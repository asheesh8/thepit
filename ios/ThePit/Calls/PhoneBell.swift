import AVFoundation
import CallKit
import PushKit
import WebRTC

/// The iPhone's own ringing and call screen. A call from ThePit looks and behaves like a phone call.
@MainActor final class PhoneBell: NSObject, Bell {
    private weak var calls: Calls?
    private let provider: CXProvider
    private let controller = CXCallController()
    private let pushes = PKPushRegistry(queue: .main)
    private weak var sound: (any Sound)?
    private var audioIsOn = false
    private var toneFor: UUID?
    /// What the phone was told about, so nothing is ended twice.
    private var known: Set<UUID> = []
    /// Where a closed phone is reached for calls. Given to the server by Notices.
    var onAddress: (Data?) -> Void = { _ in } { didSet { if let address { onAddress(address) } } }
    private var address: Data?

    override init() {
        let config = CXProviderConfiguration()
        config.supportsVideo = true
        config.maximumCallGroups = 1
        config.maximumCallsPerCallGroup = 1
        config.supportedHandleTypes = [.generic]
        // Calls with other traders stay out of the phone's own list of recent calls.
        config.includesCallsInRecents = false
        provider = CXProvider(configuration: config)
        super.init()
        provider.setDelegate(self, queue: .main)
        pushes.delegate = self
    }

    /// Only a phone that is signed in can be rung. Without a paid Apple account this simply never gives an address.
    func reach(_ on: Bool) {
        guard on != (pushes.desiredPushTypes == [.voIP]) else { return }
        pushes.desiredPushTypes = on ? [.voIP] : []
        if !on { address = nil }
    }

    var rings: Bool { true }
    func hand(to calls: Calls) { self.calls = calls }

    private func update(_ call: Calls.Call) -> CXCallUpdate {
        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .generic, value: call.room.name)
        update.localizedCallerName = call.room.name
        update.supportsHolding = false
        update.supportsGrouping = false
        update.supportsUngrouping = false
        update.supportsDTMF = false
        update.hasVideo = false
        return update
    }

    func ring(_ call: Calls.Call) async -> Bool {
        known.insert(call.id)
        do {
            try await provider.reportNewIncomingCall(with: call.id, update: update(call))
            return true
        } catch {
            known.remove(call.id)
            return false
        }
    }

    func started(_ call: Calls.Call) {
        known.insert(call.id)
        if call.stage == .ringing { toneFor = call.id }
        let start = CXStartCallAction(call: call.id, handle: CXHandle(type: .generic, value: call.room.name))
        controller.request(CXTransaction(action: start)) { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if error == nil {
                    self.provider.reportCall(with: call.id, updated: self.update(call))
                } else {
                    self.known.remove(call.id)
                    self.takeAudio()
                }
            }
        }
    }

    /// Answered inside the app. The phone's own button comes in below, as an action.
    func answered(_ call: Calls.Call) {
        guard known.contains(call.id), !answering.contains(call.id) else { return }
        controller.request(CXTransaction(action: CXAnswerCallAction(call: call.id))) { _ in }
    }
    private var answering: Set<UUID> = []

    func connected(_ call: Calls.Call) {
        toneFor = nil
        if call.mine { provider.reportOutgoingCall(with: call.id, connectedAt: nil) }
    }

    func muted(_ call: Calls.Call) {
        guard known.contains(call.id) else { return }
        controller.request(CXTransaction(action: CXSetMutedCallAction(call: call.id, muted: call.muted))) { _ in }
    }

    func use(_ sound: any Sound) {
        self.sound = sound
        if audioIsOn {
            sound.audio(true)
            tone()
        }
    }

    private func tone() { if toneFor != nil, toneFor == calls?.call?.id { sound?.ringing(true) } }

    /// Only for when the phone wouldn't take the call, so nobody else turns the audio on.
    private func takeAudio() {
        try? AVAudioSession.sharedInstance().setActive(true)
        audioIsOn = true
        sound?.audio(true)
        tone()
    }

    func end(_ id: UUID, _ why: BellEnd) {
        toneFor = nil
        answering.remove(id)
        guard known.remove(id) != nil else { return }
        switch why {
        case .me:
            controller.request(CXTransaction(action: CXEndCallAction(call: id))) { [weak self] error in
                if error != nil {
                    Task { @MainActor in self?.provider.reportCall(with: id, endedAt: nil, reason: .remoteEnded) }
                }
            }
        case .them: provider.reportCall(with: id, endedAt: nil, reason: .remoteEnded)
        case .unanswered, .busy: provider.reportCall(with: id, endedAt: nil, reason: .unanswered)
        case .elsewhere: provider.reportCall(with: id, endedAt: nil, reason: .answeredElsewhere)
        }
    }
}

extension PhoneBell: CXProviderDelegate {
    nonisolated func providerDidReset(_ provider: CXProvider) {
        MainActor.assumeIsolated {
            known = []
            calls?.hangUp()
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
        provider.reportOutgoingCall(with: action.callUUID, startedConnectingAt: nil)
        action.fulfill()
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        MainActor.assumeIsolated {
            guard let calls, calls.call?.id == action.callUUID else {
                action.fail()
                return
            }
            if calls.call?.stage == .incoming {
                answering.insert(action.callUUID)
                Task { await calls.answer() }
            }
            action.fulfill()
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        MainActor.assumeIsolated {
            // Known only when the phone's own button was pressed. Ended in the app, it's already over.
            if known.remove(action.callUUID) != nil, let calls, calls.call?.id == action.callUUID {
                if calls.call?.stage == .incoming { calls.decline() } else { calls.hangUp() }
            }
            action.fulfill()
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
        MainActor.assumeIsolated { if calls?.call?.id == action.callUUID { calls?.mute(action.isMuted) } }
        action.fulfill()
    }

    nonisolated func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        MainActor.assumeIsolated {
            audioIsOn = true
            sound?.audio(true)
            tone()
        }
    }

    nonisolated func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
        MainActor.assumeIsolated {
            audioIsOn = false
            sound?.audio(false)
        }
    }
}

extension PhoneBell: PKPushRegistryDelegate {
    nonisolated func pushRegistry(
        _ registry: PKPushRegistry,
        didUpdate credentials: PKPushCredentials,
        for type: PKPushType
    ) {
        MainActor.assumeIsolated {
            address = credentials.token
            onAddress(credentials.token)
        }
    }

    nonisolated func pushRegistry(_ registry: PKPushRegistry, didInvalidatePushTokenFor type: PKPushType) {
        MainActor.assumeIsolated {
            address = nil
            onAddress(nil)
        }
    }

    /// The phone was asleep and someone is calling. Apple stops an app that doesn't ring here, so it rings first and
    /// checks after.
    nonisolated func pushRegistry(
        _ registry: PKPushRegistry,
        didReceiveIncomingPushWith payload: PKPushPayload,
        for type: PKPushType,
        completion: @escaping () -> Void
    ) {
        let said = payload.dictionaryPayload
        MainActor.assumeIsolated {
            let room = Room(
                id: (said["room"] as? String).flatMap(UUID.init) ?? UUID(),
                name: (said["name"] as? String).map { $0.hasPrefix("@") ? String($0.dropFirst()) : $0 } ?? "Someone",
                other: (said["from"] as? String)?.lowercased()
            )
            // The live line may have rung this already.
            if let now = calls?.call, now.room.id == room.id, known.contains(now.id) {
                provider.reportNewIncomingCall(with: now.id, update: update(now)) { _ in completion() }
                return
            }
            let call = Calls.Call(room: room, stage: .incoming, mine: false)
            known.insert(call.id)
            provider.reportNewIncomingCall(with: call.id, update: update(call)) { [weak self] error in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if error != nil {
                        self.known.remove(call.id)
                    } else if let calls = self.calls {
                        calls.woken(by: call)
                    } else {
                        // The iPhone restarted and hasn't been unlocked, so the sign-in can't be read and nobody
                        // could answer. It had to ring, because Apple stops an app that doesn't.
                        self.known.remove(call.id)
                        self.provider.reportCall(with: call.id, endedAt: nil, reason: .failed)
                    }
                }
                completion()
            }
        }
    }
}

/// For the simulator, which can't ring: the app shows its own page and takes the audio itself.
@MainActor final class QuietBell: Bell {
    private weak var sound: (any Sound)?
    private var ringing = false
    var rings: Bool { false }
    func hand(to calls: Calls) {}
    func ring(_ call: Calls.Call) async -> Bool { true }
    func started(_ call: Calls.Call) { if call.stage == .ringing { sound?.ringing(true) } }
    func answered(_ call: Calls.Call) {}
    func connected(_ call: Calls.Call) {}
    func muted(_ call: Calls.Call) {}
    func use(_ sound: any Sound) {
        self.sound = sound
        try? AVAudioSession.sharedInstance().setActive(true)
        sound.audio(true)
    }
    func end(_ id: UUID, _ why: BellEnd) {
        sound?.audio(false)
        try? AVAudioSession.sharedInstance().setActive(false)
    }
}

extension Calls {
    /// Listens for calls, and lets the server know where this phone can be rung.
    func startListening(alerts: Alerts, isSignedIn: Bool) {
        if let bell = tools?.bell as? PhoneBell {
            bell.onAddress = { [alerts] address in alerts.address(.call, address) }
            alerts.onReach = { isReachable in bell.reach(isReachable) }
            bell.reach(isSignedIn)
        }
        listen()
    }
}

extension Calls.Tools {
    @MainActor static var phone: Calls.Tools {
        #if targetEnvironment(simulator)
        let bell: any Bell = QuietBell()
        #else
        let bell: any Bell = PhoneBell()
        #endif
        return Calls.Tools(
            microphone: { await AVAudioApplication.requestRecordPermission() },
            camera: { await AVCaptureDevice.requestAccess(for: .video) },
            media: { Media(routes: $0) },
            bell: bell
        )
    }
}
