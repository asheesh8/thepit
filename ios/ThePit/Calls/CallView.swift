import SwiftUI
import WebRTC

/// The page of a call: who it is, how long, and everything I can do about it in one place.
struct CallView: View {
    @Environment(Pit.self) private var pit
    @State private var writing = false
    private var calls: Calls { pit.calls }

    var body: some View {
        if let call = calls.call {
            switch call.stage {
            case .incoming: Ringing(call: call)
            case .ended(let why): Ended(call: call, why: why)
            default: if writing { NotesPage { writing = false } } else { Talking(call: call) { writing = true } }
            }
        } else if let notes = calls.unsent.first {
            KeptNotes(notes: notes)
        }
    }
}

/// A page over the whole app, with its panel at the bottom.
private struct CallPage<Top: View, Panel: View>: View {
    var question: String?
    @ViewBuilder let page: Top
    @ViewBuilder let panel: Panel

    var body: some View {
        GeometryReader { screen in
            VStack(spacing: 0) {
                page.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Tray(question: question) { panel }
            }
            .fitted(to: screen.size)
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper.ignoresSafeArea())
    }
}

// MARK: Before and after

private struct Ringing: View {
    let call: Calls.Call
    @Environment(Pit.self) private var pit

    var body: some View {
        CallPage(question: "My camera stays off until I turn it on.") {
            Person(
                call: call,
                above: "\(Bundle.main.appName) call",
                phrases: [.mine(call.room.name), .app("is calling.")]
            )
        } panel: {
            HStack(spacing: 10) {
                PanelButton(label: "Not now", filled: false, height: 72) { pit.calls.decline() }
                PanelButton(label: "Answer", height: 72) { Task { await pit.calls.answer() } }
            }
            .padding(.vertical, 8)
        }
    }
}

private struct Ended: View {
    let call: Calls.Call
    let why: String
    @Environment(Pit.self) private var pit

    var body: some View {
        if why == Calls.unanswered {
            CallPage {
                VStack(spacing: 0) {
                    BackBar(to: pit.under, back: { pit.calls.dismiss() }) { EmptyView() }
                    Person(call: call, phrases: [.mine(call.room.name), .app("didn’t answer.")])
                }
            } panel: {
                HStack(spacing: 10) {
                    PanelButton(label: "Call again") { Task { await pit.calls.start(call.room) } }
                    PanelButton(label: "Message", filled: false) {
                        pit.calls.dismiss()
                        pit.openRoom(call.room.id)
                    }
                }
                .padding(.vertical, 8)
            }
        } else {
            CallPage {
                Person(call: call, phrases: [.mine(why)])
            } panel: {
                PanelButton(label: "Done") { pit.calls.dismiss() }.padding(.vertical, 8)
            }
        }
    }
}

/// Who it is, in words and with their face.
private struct Person: View {
    let call: Calls.Call
    var above: String?
    let phrases: [Phrase]
    @Environment(\.pitScale) private var scale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    if let above { Text(above).font(.pitLabel(17)).foregroundStyle(Color.soft) }
                    Words(phrases, size: phrases.count == 1 ? 40 : 56)
                }
                if !call.room.isGroup { Photo(name: call.room.name, address: call.room.photo, size: 200 * scale) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 24).padding(.trailing, 20).padding(.top, 44 * scale)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

// MARK: During the call

private struct Talking: View {
    let call: Calls.Call
    let write: () -> Void
    @Environment(Pit.self) private var pit
    @State private var presses = 0

    private var calls: Calls { pit.calls }
    private var media: Media? { calls.sound as? Media }
    private var isTalking: Bool { if case .talking = call.stage { true } else { false } }
    private var screen: Media.Picture? { media?.pictures.first(where: \.isScreen) }

    var body: some View {
        CallPage {
            VStack(alignment: .leading, spacing: 0) {
                top
                if let screen {
                    shared(screen)
                } else if call.room.isGroup {
                    heading.padding(.horizontal, 24)
                    group
                } else {
                    alone
                }
            }
        } panel: {
            panel
        }
    }

    private var top: some View {
        HStack {
            Button {
                calls.isOpen = false
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .accessibilityHidden(true)
                    Text("Keep using the app").font(.pitButton(17)).lineLimit(1)
                }
            }
            .buttonStyle(Reach(.leading))
            Spacer(minLength: 12)
            more
        }
        .padding(.leading, 18)
        .padding(.trailing, 24)
    }

    /// What I need less often than the microphone. Stopping my screen isn't here: that stays on the page.
    private var more: some View {
        Menu {
            if canShowScreen, !call.sharing {
                Button("Show my screen") { presses += 1 }
            }
            Button("Notes", action: write)
            if call.camera {
                Button("Turn the camera around") { media?.turnAround() }
            }
        } label: {
            Text("More")
                .font(.pitButton(17))
                .foregroundStyle(Color.ink)
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                .contentShape(Rectangle())
        }
        // Apple's own button for showing a screen has to be on the page to be pressed.
        .background(alignment: .trailing) { BroadcastButton(press: presses).frame(width: 44, height: 44) }
    }

    private var canShowScreen: Bool { isTalking && (pit.screenShare.isPossible || calls.pretends) }

    /// One other person: their face takes what room there is.
    private var alone: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { room in
                Group {
                    if let picture = media?.pictures.first {
                        Video(track: picture.track).id(picture.id).frame(
                            width: room.size.width,
                            height: room.size.height
                        ).accessibilityLabel("Their camera")
                    } else {
                        // Photos are square. It fills the space down to the name, so its sides may be cut.
                        let side = max(room.size.width, room.size.height)
                        Photo(name: call.room.name, address: call.room.photo, size: side)
                            .frame(width: room.size.width, height: room.size.height)
                            .clipped()
                    }
                }
                .overlay(alignment: .topTrailing) { me.padding(10) }
            }
            heading
            lines
        }
        .padding(.horizontal, 24).padding(.bottom, 14)
    }

    /// Someone shows a screen. It gets the full width, and whatever height is left.
    private func shared(_ screen: Media.Picture) -> some View {
        let name = call.room.isGroup ? call.room.names[screen.person] ?? "Someone" : call.room.name
        return VStack(alignment: .leading, spacing: 14) {
            Video(track: screen.track, whole: true).id(screen.id).accessibilityLabel("Their screen").frame(
                maxWidth: .infinity,
                maxHeight: .infinity
            ).background(Color.ground)
                .overlay(alignment: .topTrailing) { me.padding(10) }
            HStack(spacing: 14) {
                Photo(
                    name: name,
                    address: call.room.isGroup ? call.room.photos[screen.person] : call.room.photo,
                    size: 60
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.pitBold(26)).tracking(-0.6).lineLimit(1).minimumScaleFactor(0.6)
                    HStack(spacing: 0) {
                        Text("Showing a screen, ")
                        Elapsed(stage: call.stage)
                    }.font(.pitLabel(16)).foregroundStyle(Color.soft)
                }
            }
            .padding(.horizontal, 24)
            lines.padding(.horizontal, 24)
        }
        .padding(.bottom, 14)
    }

    private var group: some View {
        let mine = pit.sync.session?.user.key ?? "me"
        let others = calls.people.subtracting([mine]).sorted {
            (call.room.names[$0] ?? "") < (call.room.names[$1] ?? "")
        }
        return VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                    ForEach(others, id: \.self) { id in
                        Tile(
                            name: call.room.names[id] ?? "someone",
                            photo: call.room.photos[id],
                            track: media?.pictures.first { $0.person == id }?.track
                        )
                    }
                    Tile(
                        name: "me",
                        letter: pit.floor.me?.name,
                        photo: pit.floor.me?.photo,
                        track: call.camera ? media?.mine : nil,
                        mirrored: media?.front ?? true
                    )
                }
                .padding(.top, 10)
            }
            .scrollBounceBehavior(.basedOnSize)
            // Under the faces and not among them, so it can't scroll away.
            lines
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 14)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(call.room.name).font(.pitBold(call.room.isGroup ? 30 : 40)).tracking(-1).lineLimit(1)
                .minimumScaleFactor(0.5).accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                Text(status)
                Elapsed(stage: call.stage)
            }.font(.pitLabel(17)).foregroundStyle(Color.soft)
        }
    }

    private var status: String {
        switch call.stage {
        case .ringing: "Calling"
        case .talking: call.room.isGroup ? "\(calls.people.count) people, " : "On a call, "
        default: call.room.isGroup ? "Nobody else is here yet" : "Connecting"
        }
    }

    /// What I should know. A red bar stands beside it, so it isn't missed.
    @ViewBuilder private var lines: some View {
        if call.sharing {
            HStack(spacing: 12) {
                CallWarning(words: "They can see my whole screen. My balance too, if I open it.")
                Spacer(minLength: 0)
                PanelButton(label: "Stop", filled: false, height: 48) { pit.screenShare.stop() }
                    .frame(width: 84)
                    .accessibilityLabel("Stop showing my screen")
            }
        }
        if let problem = calls.problem { CallWarning(words: problem) }
    }

    /// What my camera sees, in the corner.
    @ViewBuilder private var me: some View {
        if call.camera, let mine = media?.mine {
            Video(track: mine).scaleEffect(x: media?.front ?? true ? -1 : 1).frame(width: 96, height: 128).clipped()
                .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 2) }.accessibilityLabel("My camera")
        }
    }

    private var panel: some View {
        VStack(spacing: 12) {
            HStack(spacing: 1) {
                SwitchButton(label: "Mute", symbol: .mute, isOn: call.muted) { calls.mute(!call.muted) }
                SwitchButton(label: "Speaker", symbol: .speaker, isOn: call.loud) { calls.loud(!call.loud) }
                SwitchButton(label: "Camera", symbol: .camera, isOn: call.camera) {
                    Task { await calls.camera(!call.camera) }
                }
            }
            .padding(1)
            .background(Color.panelLine)
            SquareButton(label: "Hang up", symbol: "phone.down.fill", ends: true) { calls.hangUp() }
                .background(Color.card).overlay {
                    Rectangle().strokeBorder(Color.panelLine, lineWidth: 1).allowsHitTesting(false)
                }
        }
        .padding(.bottom, 8)
    }
}

/// One thing I can turn on or off. Dark means on.
private struct SwitchButton: View {
    let label: String
    let symbol: Symbol
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                SymbolPicture(symbol: symbol, size: 20)
                    .frame(height: 26)
                Text(label)
                    .font(.pitButton(15))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 66)
            .foregroundStyle(isOn ? Color.onInk : .ink)
            .background(isOn ? Color.on : .card)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityValue(isOn ? "on" : "off")
    }
}

/// One person in a group's call, by camera or by photo.
private struct Tile: View {
    let name: String
    var letter: String?
    let photo: String?
    let track: RTCVideoTrack?
    var mirrored = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.ground.aspectRatio(1.15, contentMode: .fit).overlay {
                if let track {
                    Video(track: track).scaleEffect(x: mirrored ? -1 : 1)
                } else {
                    GeometryReader { room in
                        Photo(name: letter ?? name, address: photo, size: max(room.size.width, room.size.height)).frame(
                            width: room.size.width,
                            height: room.size.height
                        ).clipped()
                    }
                }
            }
            .clipped()
            Text(name).font(.pitButton(16)).lineLimit(1).padding(.horizontal, 10).frame(minHeight: 34)
        }
        .background(Color.card)
        .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1) }
        .accessibilityElement(children: .ignore).accessibilityLabel(track == nil ? name : "\(name), camera on")
    }
}

private struct CallWarning: View {
    let words: String
    var body: some View {
        Text(words).font(.pitButton(16)).fixedSize(horizontal: false, vertical: true).padding(.leading, 14).padding(
            .vertical,
            2
        )
        .overlay(alignment: .leading) { Color.mark.frame(width: 4) }
    }
}

/// How long the call has gone on.
private struct Elapsed: View {
    let stage: Calls.Stage
    var body: some View {
        if case .talking(let since) = stage {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let seconds = max(0, Int(Clock.now.timeIntervalSince(since)))
                Text(
                    verbatim: seconds >= 3600
                        ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
                        : String(format: "%d:%02d", seconds / 60, seconds % 60)
                ).monospacedDigit()
            }
            .accessibilityLabel("Time on the call")
        }
    }
}

/// The call, while the trader looks at something else.
struct CallStrip: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        if let call = pit.calls.call, !pit.calls.isOpen {
            Button {
                pit.calls.isOpen = true
            } label: {
                HStack(spacing: 8) {
                    Text(call.stage == .incoming ? "\(call.room.name) is calling" : "On a call with \(call.room.name)")
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Elapsed(stage: call.stage)
                    Text(call.stage == .incoming ? "Open" : "Go back")
                }
                .font(.pitButton(16))
                .padding(.horizontal, 24)
                .frame(minHeight: 44)
                .foregroundStyle(Color.onInk)
                .background(Color.on.ignoresSafeArea(edges: .top))
            }
            .buttonStyle(Pressed())
            .accessibilityIdentifier("call strip")
        }
    }
}

// MARK: Notes

/// Where I write during the call. The call goes on.
private struct NotesPage: View {
    let done: () -> Void
    @Environment(Pit.self) private var pit
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var calls = pit.calls
        VStack(spacing: 0) {
            BackBar(to: "Call", back: done) { EmptyView() }
            TitleBar(title: "My notes", note: calls.call.map { "Call with \($0.room.name)" }) { EmptyView() }
            Hair()
            TextField(
                "",
                text: $calls.notes,
                prompt: Text("What do I want to remember?").foregroundStyle(Color.soft),
                axis: .vertical
            )
            .font(.custom(PitFont.regular, size: 21, relativeTo: .body)).tint(Color.panelMark)
            .focused($focused)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.card).contentShape(Rectangle()).onTapGesture { focused = true }
            .accessibilityLabel("Call notes")
            // A chat message holds 2,000, and the heading needs some of it.
            .onChange(of: calls.notes) { _, new in if new.count > 1900 { calls.notes = String(new.prefix(1900)) } }
            Hair()
            Text("Only I can see this. After the call I can send it to the chat.").font(.pitLabel(15)).foregroundStyle(
                Color.soft
            ).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.vertical, 12)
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

    private var with: String {
        guard let lasted = notes.lasted else { return "With \(notes.room.name)" }
        return lasted < 60
            ? "Under a minute with \(notes.room.name)" : "\(Int(lasted / 60).of("minute")) with \(notes.room.name)"
    }

    var body: some View {
        let calls = pit.calls
        CallPage {
            VStack(spacing: 0) {
                TitleBar(title: "Call over", note: with) { EmptyView() }
                Hair()
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        BlockTitle(title: "My notes")
                        Block {
                            Text(notes.words).font(.custom(PitFont.regular, size: 19, relativeTo: .body)).fixedSize(
                                horizontal: false,
                                vertical: true
                            ).padding(14)
                        }
                        Text("Only I can see this unless I send it.").font(.pitLabel(15)).foregroundStyle(Color.soft)
                            .padding(.horizontal, 26)
                        if let problem = calls.problem { CallWarning(words: problem).padding(.horizontal, 26) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
                }
                .background(Color.ground)
            }
        } panel: {
            VStack(spacing: 10) {
                PanelButton(label: calls.sending ? "Sending" : "Send it to the chat") {
                    Task { await calls.send(notes) }
                }.disabled(calls.sending)
                PanelButton(label: "Throw it away", filled: false) { calls.throwAway(notes) }.disabled(calls.sending)
            }
            .padding(.bottom, 8)
        }
    }
}
