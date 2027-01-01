import SwiftUI
import WebRTC

/// The call as a sentence. Faces and charts take the white page when someone shows them.
struct CallView: View {
    @Environment(Pit.self) private var pit
    private var calls: Calls { pit.calls }

    var body: some View {
        if let call = calls.call {
            GeometryReader { screen in
                VStack(spacing: 0) {
                    top(call)
                    page(call).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    Tray { panel(call) }
                }
                .fitted(to: screen.size)
            }
            .foregroundStyle(Color.pit)
            .background(Color.white.ignoresSafeArea())
        }
    }

    private func top(_ call: Calls.Call) -> some View {
        TopBar(left: title(call)) {
            if call.stage != .incoming, !isOver(call) {
                Button("Back to the app") { calls.isOpen = false }.frame(minWidth: 44, minHeight: 44, alignment: .trailing)
            }
        }
    }

    private func title(_ call: Calls.Call) -> String {
        switch call.stage {
        case .incoming: "Call"
        case .ended: "Call over"
        default: call.room.isGroup ? call.room.name : "On a call"
        }
    }

    private func isOver(_ call: Calls.Call) -> Bool { if case .ended = call.stage { true } else { false } }

    @ViewBuilder private func page(_ call: Calls.Call) -> some View {
        let media = calls.sound as? Media
        let seen = media?.pictures ?? []
        if !seen.isEmpty || call.camera {
            Pictures(seen: seen, mine: call.camera ? media?.mine : nil, front: media?.front ?? true)
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 0) { Text("\(call.room.name)  "); Elapsed(stage: call.stage) }
                        .font(.pitButton(18)).lineLimit(1)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(.white).padding(.leading, 24)
                }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    sentence(call)
                    if case .talking = call.stage { Elapsed(stage: call.stage).font(.pitBold(64)).tracking(-2).monospacedDigit() }
                    if call.muted { Words([.app("They can’t hear me.")], size: 25) }
                    if let problem = calls.problem { Words([.mine(problem)], size: 25) }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.top, 10)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    @ViewBuilder private func sentence(_ call: Calls.Call) -> some View {
        let name = call.room.name
        switch call.stage {
        case .incoming: Words([.mine(name), .app("is calling.")], size: 72)
        case .ringing: Words([.app("I’m calling"), .mine(name + ".")], size: 72)
        case .joining: Words(call.room.isGroup ? [.app("I’m in"), .mine(name + "."), .app("Nobody else is here yet.")] : [.app("Connecting to"), .mine(name + ".")], size: 62)
        case .talking: Words([.app("I’m talking to"), .mine(name + ".")], size: 72)
        case .ended(let why): Words([.mine(why)], size: 62)
        }
    }

    @ViewBuilder private func panel(_ call: Calls.Call) -> some View {
        switch call.stage {
        case .incoming:
            Shout(label: "Answer") { Task { await calls.answer() } }
            Shout(label: "Not now") { calls.decline() }
        case .ended:
            Plain(label: "Done") { calls.dismiss() }
        default:
            toggle("Mute", on: call.muted) { calls.mute(!call.muted) }
            toggle("Speaker", on: call.loud) { calls.loud(!call.loud) }
            toggle("My camera", on: call.camera) { Task { await calls.camera(!call.camera) } }
            if call.camera { Plain(label: "Turn the camera around") { (calls.sound as? Media)?.turnAround() } }
            Main(label: "Hang up") { calls.hangUp() }.padding(.vertical, 10)
        }
    }

    private func toggle(_ label: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(label).font(.pitBold(34)).tracking(-0.9)
                    Spacer()
                    Text(on ? "on" : "off").font(on ? .pitButton(20) : .pitLabel(20))
                }
                .frame(minHeight: 56)
                Rule(faint: true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityLabel(label)
        .accessibilityValue(on ? "on" : "off")
    }
}

/// How long the call has gone on.
private struct Elapsed: View {
    let stage: Calls.Stage
    var body: some View {
        if case .talking(let since) = stage {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let seconds = max(0, Int(Clock.now.timeIntervalSince(since)))
                Text(verbatim: seconds >= 3600 ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60) : String(format: "%d:%02d", seconds / 60, seconds % 60))
            }
            .accessibilityLabel("Time on the call")
        }
    }
}

/// A shared chart gets the whole page. Otherwise everyone shares it evenly, and I'm in the corner.
private struct Pictures: View {
    let seen: [Media.Picture]
    let mine: RTCVideoTrack?
    let front: Bool

    var body: some View {
        let screens = seen.filter(\.isScreen)
        let shown = screens.isEmpty ? seen : screens
        Group {
            if shown.isEmpty, let mine {
                Video(track: mine).scaleEffect(x: front ? -1 : 1).accessibilityLabel("My camera")
            } else {
                VStack(spacing: 2) {
                    ForEach(shown) { picture in
                        Video(track: picture.track, whole: picture.isScreen).accessibilityLabel(picture.isScreen ? "Their screen" : "Their camera")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.pit)
        .overlay(alignment: .bottomTrailing) {
            if let mine, !shown.isEmpty {
                Video(track: mine).scaleEffect(x: front ? -1 : 1).frame(width: 96, height: 132)
                    .overlay { Rectangle().strokeBorder(.white, lineWidth: 2) }.padding(16).accessibilityLabel("My camera")
            }
        }
        .clipped()
    }
}

/// The call, while the trader looks at something else.
struct CallStrip: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        if let call = pit.calls.call, !pit.calls.isOpen {
            Button { pit.calls.isOpen = true } label: {
                HStack {
                    Text(call.stage == .incoming ? "\(call.room.name) is calling" : "On a call with \(call.room.name)").lineLimit(1)
                    Spacer()
                    Elapsed(stage: call.stage).monospacedDigit()
                }
                .font(.pitButton(17))
                .padding(.horizontal, 24)
                .frame(minHeight: 48)
                .foregroundStyle(.white)
                .background(Color.pit.ignoresSafeArea(edges: .top))
            }
            .buttonStyle(Pressed())
            .accessibilityIdentifier("call strip")
        }
    }
}
