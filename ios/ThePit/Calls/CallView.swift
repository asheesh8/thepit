import SwiftUI
import WebRTC

/// The call as a sentence. Faces and charts take the white page when someone shows them.
struct CallView: View {
    @Environment(Pit.self) private var pit
    @State private var writing = false
    @State private var presses = 0
    private var calls: Calls { pit.calls }

    var body: some View {
        if let call = calls.call {
            if writing, !isOver(call), call.stage != .incoming { NotesPage { writing = false } } else { talk(call) }
        } else if let notes = calls.unsent.first {
            KeptNotes(notes: notes)
        }
    }

    private func talk(_ call: Calls.Call) -> some View {
            GeometryReader { screen in
                VStack(spacing: 0) {
                    top(call)
                    page(call).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    Tray { panel(call) }
                }
                .fitted(to: screen.size)
            }
            .foregroundStyle(Color.ink)
            .background(Color.paper.ignoresSafeArea())
    }

    private func top(_ call: Calls.Call) -> some View {
        TopBar(left: title(call)) {
            if call.stage != .incoming, !isOver(call) {
                Button("Back to the app") { calls.isOpen = false }.buttonStyle(Reach(.trailing))
            }
        }
    }

    private func title(_ call: Calls.Call) -> String {
        switch call.stage {
        case .incoming: "Call"
        case .ended: "Call over"
        case .ringing, .joining: call.room.isGroup ? call.room.name : "Calling"
        default: call.room.isGroup ? call.room.name : "On a call"
        }
    }

    /// Who else is in a group's call right now.
    private func here(_ call: Calls.Call) -> [String] {
        calls.people.subtracting([pit.sync.session?.user.key ?? ""]).map { call.room.names[$0] ?? "someone" }.sorted()
    }

    private func isOver(_ call: Calls.Call) -> Bool { if case .ended = call.stage { true } else { false } }

    @ViewBuilder private func page(_ call: Calls.Call) -> some View {
        let media = calls.sound as? Media
        let seen = media?.pictures ?? []
        if !seen.isEmpty || call.camera {
            CallPictures(seen: seen, mine: call.camera ? media?.mine : nil, front: media?.front ?? true)
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 0) { Text("\(call.room.name)  "); Elapsed(stage: call.stage) }
                        .font(.pitButton(18)).lineLimit(1)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Color.paper).padding(.leading, 24)
                }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    sentence(call)
                    if case .talking = call.stage { Elapsed(stage: call.stage).font(.pitBold(64)).tracking(-2).monospacedDigit() }
                    if call.room.isGroup, case .talking = call.stage { Words([.app("With"), .mine(here(call).formatted(.list(type: .and).locale(Locale(identifier: "en_US"))) + ".")], size: 25) }
                    if call.sharing { Words([.app("They can see"), .mine("my whole screen."), .app("My balance too, if I open it.")], size: 25) }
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
            if pit.screenShare.isPossible, isTalking(call) {
                toggle("My screen", on: call.sharing) { if call.sharing { pit.screenShare.stop() } else { presses += 1 } }
                    .background(alignment: .trailing) { BroadcastButton(press: presses).frame(width: 44, height: 44) }
            }
            toggle("Notes", on: !calls.notes.isEmpty, says: calls.notes.isEmpty ? "" : "written") { writing = true }
            if call.camera { Plain(label: "Turn the camera around") { (calls.sound as? Media)?.turnAround() } }
            Main(label: "Hang up") { calls.hangUp() }.padding(.vertical, 10)
        }
    }

    private func isTalking(_ call: Calls.Call) -> Bool { if case .talking = call.stage { true } else { false } }

    private func toggle(_ label: String, on: Bool, says: String? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(label).font(.pitBold(34)).tracking(-0.9)
                    Spacer()
                    Text(says ?? (on ? "on" : "off")).font(on ? .pitButton(20) : .pitLabel(20))
                }
                .frame(minHeight: 56)
                Rule(faint: true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityLabel(label)
        .accessibilityValue(says ?? (on ? "on" : "off"))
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
private struct CallPictures: View {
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
                let wide = shown.count > 3 ? 2 : 1
                VStack(spacing: 2) {
                    ForEach(0..<(shown.count + wide - 1) / wide, id: \.self) { row in
                        HStack(spacing: 2) {
                            ForEach(shown[(row * wide)..<min((row + 1) * wide, shown.count)]) { picture in
                                Video(track: picture.track, whole: picture.isScreen).accessibilityLabel(picture.isScreen ? "Their screen" : "Their camera")
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.panel)
        .overlay(alignment: .bottomTrailing) {
            if let mine, !shown.isEmpty {
                Video(track: mine).scaleEffect(x: front ? -1 : 1).frame(width: 96, height: 132)
                    .overlay { Rectangle().strokeBorder(Color.paper, lineWidth: 2) }.padding(16).accessibilityLabel("My camera")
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
                .foregroundStyle(Color.panelInk)
                .background(Color.panel.ignoresSafeArea(edges: .top))
            }
            .buttonStyle(Pressed())
            .accessibilityIdentifier("call strip")
        }
    }
}

/// Where I write during the call. The call goes on.
private struct NotesPage: View {
    let done: () -> Void
    @Environment(Pit.self) private var pit
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var calls = pit.calls
        VStack(spacing: 0) {
            TopBar(left: calls.call.map { "Notes, with \($0.room.name)" } ?? "Notes") { Button("Back to the call", action: done).buttonStyle(Reach(.trailing)) }
            TextField("", text: $calls.notes, prompt: Text("What do I want to remember?").foregroundStyle(Color.soft.opacity(0.75)), axis: .vertical)
                .font(.custom(PitFont.bold, size: 32, relativeTo: .title)).tracking(-0.8).tint(Color.mark)
                .focused($focused)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, 24).padding(.trailing, 20).padding(.top, 10)
                .accessibilityLabel("Call notes")
                // A chat message holds 2,000, and the heading needs some of it.
                .onChange(of: calls.notes) { _, new in if new.count > 1900 { calls.notes = String(new.prefix(1900)) } }
            Text("Only I see this. After the call I can send it to the chat.").font(.pitLabel(16)).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24).padding(.vertical, 14)
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper.ignoresSafeArea())
        .onAppear { focused = true }
    }
}

/// After the call: the notes go to the chat or nowhere.
private struct KeptNotes: View {
    let notes: Calls.Notes
    @Environment(Pit.self) private var pit

    var body: some View {
        let calls = pit.calls
        GeometryReader { screen in
            VStack(spacing: 0) {
                TopBar(left: "Call over") { EmptyView() }
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Words([.app("While we talked I wrote"), .mine("“\(notes.words)”")], size: notes.words.count > 120 ? 32 : 52)
                        if let problem = calls.problem { Words([.mine(problem)], size: 25) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 24).padding(.trailing, 20).padding(.top, 10)
                }
                .scrollBounceBehavior(.basedOnSize)
                Tray(question: notes.room.isGroup ? "Everyone in \(notes.room.name) would see it." : "\(notes.room.name) would see it.") {
                    Main(label: calls.sending ? "Sending" : "Send it to the chat") { Task { await calls.send(notes) } }.disabled(calls.sending)
                    Plain(label: "Throw it away") { calls.throwAway(notes) }.padding(.vertical, 6)
                }
            }
            .fitted(to: screen.size)
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper.ignoresSafeArea())
    }
}

/// Whoever is on camera stays in sight while I use the app. It starts below the big numbers, and can be dragged out of the way.
struct CallPicture: View {
    @Environment(Pit.self) private var pit
    @State private var place = CGSize.zero
    @GestureState private var pull = CGSize.zero
    /// Width over height, once the first picture is in.
    @State private var shape = 1.6

    var body: some View {
        if !pit.calls.isOpen, let seen = (pit.calls.sound as? Media)?.pictures, let picture = seen.first(where: \.isScreen) ?? seen.first {
            let size = picture.isScreen ? CGSize(width: min(190, 146 * shape), height: min(146, 190 / shape)) : CGSize(width: 104, height: 146)
            Video(track: picture.track, whole: picture.isScreen, onShape: { shape = $0 })
                .id(picture.id)
                .frame(width: size.width, height: size.height)
                .background(Color.panel)
                .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 2) }
                .contentShape(Rectangle())
                .onTapGesture { pit.calls.isOpen = true }
                .offset(x: place.width + pull.width, y: place.height + pull.height)
                .gesture(DragGesture(minimumDistance: 8).updating($pull) { now, pull, _ in pull = now.translation }
                    .onEnded { place.width += $0.translation.width; place.height += $0.translation.height })
                .padding(.trailing, 20).padding(.bottom, 290)
                .accessibilityElement().accessibilityLabel(picture.isScreen ? "Their screen" : "Their camera").accessibilityAddTraits(.isButton)
                .accessibilityAction { pit.calls.isOpen = true }
        }
    }
}
