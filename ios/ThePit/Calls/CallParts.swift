import Foundation

/// The voices and cameras of a call.
@MainActor protocol Sound: AnyObject {
    var muted: Bool { get set }
    var loud: Bool { get set }
    var onScreens: (Set<String>) -> Void { get set }
    func peer(_ id: String, _ news: @escaping @MainActor (PeerNews) -> Void) -> any Peer
    /// Turns my camera on or off. False when there isn't one.
    func show(_ on: Bool) -> Bool
    /// Adds my screen to the call or takes it out. Returns the name of its stream.
    func share(_ on: Bool) -> String
    func screen(_ id: String, _ stream: String, _ on: Bool)
    func forget(_ id: String)
    /// The phone has given the call its audio, or taken it back.
    func audio(_ on: Bool)
    /// The tone I hear while the other phone rings.
    func ringing(_ on: Bool)
    func stop()
}

enum BellEnd { case me, them, unanswered, elsewhere, busy }

/// How the phone rings and shows the call outside the app.
@MainActor protocol Bell: AnyObject {
    /// False where the phone can't ring by itself, so the app shows its own page.
    var rings: Bool { get }
    func hand(to calls: Calls)
    func ring(_ call: Calls.Call) async -> Bool
    func started(_ call: Calls.Call)
    func answered(_ call: Calls.Call)
    func connected(_ call: Calls.Call)
    func muted(_ call: Calls.Call)
    func use(_ sound: any Sound)
    func end(_ id: UUID, _ why: BellEnd)
}
