import SwiftUI

/// Every chat, newest first. Bold means it hasn't been read.
struct ChatList: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let floor = pit.floor
        ScrollView {
            LazyVStack(spacing: 0) {
                if floor.chats?.isEmpty == true {
                    VStack(alignment: .leading, spacing: 20) {
                        Words([.app("No chats"), .mine("yet.")], size: 60)
                        Words([.app("I can write to people I follow who follow me back.")], size: 25)
                    }
                    .padding(.leading, 24).padding(.trailing, 20).padding(.top, 10)
                }
                ForEach(floor.chats ?? []) { ChatRow(chat: $0) }
            }
        }
        .contentMargins(.bottom, 130, for: .scrollContent)
        .refreshable { await floor.load(.chats) }
        // Keeps up while it is being looked at.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                if !Task.isCancelled, floor.path.isEmpty { await floor.load(.chats) }
            }
        }
        .transition(.opacity)
    }
}

/// A chat's face and name, the same size in the list and on its own page, so it can travel between them.
private struct ChatName: View {
    let name: String
    var photo: String?
    var bold = true
    var body: some View {
        HStack(spacing: 12) {
            Photo(name: name, address: photo, size: 44)
            Text(name).font(bold ? .pitBold(24) : .custom(PitFont.regular, fixedSize: 24)).tracking(-0.5).lineLimit(1).minimumScaleFactor(0.6)
        }
    }
}

private struct ChatRow: View {
    let chat: FloorChat
    @Environment(Pit.self) private var pit
    @State private var top: CGFloat = 0

    var body: some View {
        let floor = pit.floor, new = floor.isNew(chat), key = AnyHashable(chat.id)
        Button { floor.open(.chat(chat.id), lifting: key, from: top) } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    ChatName(name: chat.name, photo: chat.photo, bold: new)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top = $0 }
                        .opacity(floor.isLifted(key) ? 0 : 1)
                    Spacer(minLength: 12)
                    Text(new ? "New" : chat.at.onTheFloor).font(new ? .pitButton(14) : .pitLabel(14)).foregroundStyle(new ? Color.mark : Color.soft)
                }
                Text(line).font(new ? .pitButton(17) : .custom(PitFont.regular, size: 17, relativeTo: .body)).foregroundStyle(new ? Color.ink : Color.soft).lineLimit(1).padding(.leading, 56)
            }
            .padding(.leading, 24).padding(.trailing, 20).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { Hair() }
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(chat.name), \(new ? "new, " : "")\(line)")
        .accessibilityAddTraits(.isButton)
    }

    private var line: String {
        guard let last = chat.last else { return "Nothing written yet" }
        let said = CallWords.short(last.body), mine = last.by == pit.floor.me?.id
        if CallWords.isCall(last.body) { return "\(mine ? "I" : last.name) \(said)" }
        return mine ? "Me: \(said)" : chat.group ? "\(last.name): \(said)" : said
    }
}

/// One chat. My words are white on red and come out of the red panel where I typed them.
struct ChatView: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var lines: [Line]?
    @State private var text = ""
    @State private var open: UUID?
    /// One of us stopped following the other. What was said can still be read.
    @State private var closed = false
    @State private var leaving = false

    /// A message keeps its own key from the moment it is sent, so it doesn't jump when the server has it.
    private struct Line: Identifiable, Equatable {
        enum State { case sending, sent, failed }
        let id: UUID
        var message: FloorMessage
        var state = State.sent
    }

    var body: some View {
        let floor = pit.floor, chat = floor.chats?.first { $0.id == id }
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                Button { if let chat, !chat.group, let who = chat.people.first { floor.open(.person(who.id)) } } label: { ChatName(name: chat?.name ?? "", photo: chat?.photo).modifier(Lead()) }
                    .buttonStyle(Pressed()).disabled(chat?.group != false)
                Spacer(minLength: 12)
                if let chat, pit.calls.canCall {
                    Button("Call") { call(chat) }.font(.pitButton(18)).buttonStyle(Reach(.trailing)).padding(.trailing, 14).modifier(Settles(by: 0))
                        .accessibilityLabel("Call \(chat.name)")
                }
                Button("Done", action: leave).font(.pitLabel(15)).buttonStyle(Reach(.trailing)).modifier(Settles(by: 0))
            }
            .padding(.horizontal, 24).padding(.top, 4)
            if let chat, chat.group {
                HStack(alignment: .center, spacing: 12) {
                    Text((chat.people.map(\.name) + ["me"]).formatted(.list(type: .and))).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    if !chat.mine { Button("Leave") { leaving = true }.buttonStyle(Reach(.trailing)) }
                }
                .font(.pitLabel(15)).padding(.horizontal, 24).padding(.bottom, pit.calls.canCall ? 0 : 4).modifier(Settles(by: 0))
                .confirmationDialog("Leave \(chat.name)?", isPresented: $leaving, titleVisibility: .visible) {
                    Button("Leave it", role: .destructive) { Task { if let me = floor.me, await floor.part(chat, from: me.id) { leave() } } }
                } message: { Text("I won’t see what they write after that.") }
                if pit.calls.canCall {
                    Button("Notes we share") { floor.open(.notes(id)) }.font(.pitButton(17)).buttonStyle(Reach()).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24).modifier(Settles(by: 0))
                }
            }
            Hair().modifier(Settles(by: 0))
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 6) {
                        if lines?.isEmpty == true { Words([.app("Nothing written yet.")], size: 25).padding(.leading, 24) }
                        ForEach(Array((lines ?? []).enumerated()), id: \.element.id) { i, line in
                            row(line, after: i > 0 ? lines![i - 1] : nil, in: chat?.group == true ? chat : nil)
                                .transition(still ? .opacity : line.message.by == floor.me?.id ? .offset(y: 90) : .offset(y: 14).combined(with: .opacity))
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                }
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                .modifier(Settles())
                .onChange(of: lines?.last?.id) { old, _ in if old != nil { withAnimation(.settle) { scroll.scrollTo("end", anchor: .bottom) } } }
            }
            FloorTray(tabs: false) {
                if closed {
                    Text("We can’t write to each other unless we both follow each other.").font(.pitButton(20)).fixedSize(horizontal: false, vertical: true).padding(.bottom, 14)
                } else {
                    HStack(alignment: .bottom, spacing: 14) {
                        Typing(label: chat.map { "Message \($0.name)" } ?? "Message", text: $text, limit: 2000, focus: false)
                        Button("Send", action: send).font(.pitButton(21)).buttonStyle(Reach(.trailing)).disabled(text.trimmed.isEmpty).opacity(text.trimmed.isEmpty ? 0.6 : 1)
                    }
                    .padding(.bottom, 14)
                }
            }
        }
        .task(id: chat?.id) {
            guard let chat, !chat.group, let other = chat.people.first else { return }
            if let person = try? await floor.home?.person(other.id) { closed = !person.canWrite }
        }
        .task {
            if floor.chats?.contains(where: { $0.id == id }) != true { await floor.load(.chats) }
            while !Task.isCancelled {
                if floor.path.last?.page == .chat(id) { await load() }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    @ViewBuilder private func row(_ line: Line, after: Line?, in group: FloorChat?) -> some View {
        let message = line.message, mine = message.by == pit.floor.me?.id
        let pause = after.map { message.at.timeIntervalSince($0.message.at) > 600 } ?? true
        VStack(spacing: 4) {
            if pause { Text(message.at.onTheFloor == message.at.formatted(date: .omitted, time: .shortened) ? message.at.onTheFloor : "\(message.at.onTheFloor), \(message.at.formatted(date: .omitted, time: .shortened))").font(.pitLabel(14)).foregroundStyle(Color.soft).padding(.vertical, 8) }
            if CallWords.isCall(message.body) {
                // Tapping joins while it's going on, and calls back after.
                Button { if let chat = pit.floor.chats?.first(where: { $0.id == id }) { call(chat) } } label: {
                    Text(mine ? "I started a call" : "\(message.name) started a call").font(.pitButton(17)).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(Pressed()).disabled(!pit.calls.canCall).accessibilityHint("Joins it, or calls back")
            } else if let notes = CallWords.notes(in: message.body) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(mine ? "My notes from the call" : "\(message.name)’s notes from the call").font(.pitButton(15))
                    Text(notes).font(.custom(PitFont.regular, size: 22, relativeTo: .body)).tracking(-0.3).multilineTextAlignment(.leading)
                }
                .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Hair() }.overlay(alignment: .bottom) { Hair() }
                .padding(.leading, 24).padding(.trailing, 20).padding(.vertical, 6)
                .accessibilityElement(children: .combine)
            } else if mine {
                HStack(spacing: 0) {
                    Spacer(minLength: 64)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(message.body).font(.custom(PitFont.medium, size: 20, relativeTo: .body)).tracking(-0.2).multilineTextAlignment(.leading)
                            .padding(.leading, 16).padding(.trailing, 20).padding(.vertical, 10).foregroundStyle(Color.saidInk).background(Color.said)
                        if line.state == .failed { Button("Not sent. Try again") { again(line) }.font(.pitButton(15)).buttonStyle(Reach()).padding(.trailing, 20) }
                    }
                }
                .accessibilityElement(children: line.state == .failed ? .contain : .ignore)
                .accessibilityLabel("Me: \(message.body)")
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    if let group, pause || after?.message.by != message.by {
                        HStack(spacing: 8) {
                            Photo(name: message.name, address: group.people.first { $0.id == message.by }?.photo, size: 28)
                            Text(message.name).font(.pitButton(15))
                        }
                        .padding(.top, 6)
                    }
                    Button { withAnimation(.settle) { open = open == line.id ? nil : line.id } } label: {
                        Text(message.body).font(.custom(PitFont.regular, size: 20, relativeTo: .body)).tracking(-0.2).multilineTextAlignment(.leading).padding(.vertical, 6).contentShape(Rectangle())
                    }
                    .buttonStyle(Pressed()).accessibilityLabel("\(message.name): \(message.body)").accessibilityHint("Shows a way to report it")
                    if open == line.id {
                        Button("Report") { open = nil; pit.floor.open(.report(Reported(.message, message.id, by: message.by, name: message.name))) }.font(.pitButton(17)).buttonStyle(Reach()).transition(.opacity)
                    }
                }
                .padding(.leading, 24).padding(.trailing, 64).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func call(_ chat: FloorChat) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        Task { await pit.calls.start(Room(id: chat.id, name: chat.name, isGroup: chat.group, other: chat.group ? nil : chat.people.first?.id.key,
                                           names: Dictionary(chat.people.map { ($0.id.key, $0.name) }, uniquingKeysWith: { a, _ in a }),
                                           photos: Dictionary(chat.people.compactMap { who in who.photo.map { (who.id.key, $0) } }, uniquingKeysWith: { a, _ in a }))) }
    }

    // MARK: Keeping up

    private func load() async {
        guard let home = pit.floor.home else { return }
        do {
            let first = lines == nil
            let new = try await home.messages(in: id, since: lines?.last { $0.state == .sent }?.message.at)
            if first { lines = new.map { Line(id: $0.id, message: $0) } } else { withAnimation(.settle) { take(new) } }
            if let last = new.last { pit.floor.saw(last, in: id) }
        } catch is CancellationError {} catch {
            // Said once, not every three seconds.
            if lines == nil { lines = []; pit.floor.problem = Floor.words(for: error) }
        }
    }

    private func take(_ new: [FloorMessage]) {
        for message in new where lines?.contains(where: { $0.message.id == message.id }) == false {
            // It was sent from here, and this answer came first.
            if let i = lines?.firstIndex(where: { $0.state == .sending && $0.message.by == message.by && $0.message.body == message.body }) {
                lines![i].message = message; lines![i].state = .sent
            } else {
                lines?.append(Line(id: message.id, message: message))
            }
        }
    }

    private func send() {
        let words = text.trimmed
        guard !words.isEmpty, lines != nil, let me = pit.floor.me else { return }
        text = ""
        let line = Line(id: UUID(), message: FloorMessage(id: UUID(), by: me.id, name: me.name, body: words, at: Clock.now), state: .sending)
        withAnimation(.settle) { lines!.append(line) }
        deliver(line)
    }

    private func again(_ line: Line) {
        guard let i = lines?.firstIndex(where: { $0.id == line.id }) else { return }
        lines![i].state = .sending
        deliver(line)
    }

    private func deliver(_ line: Line) {
        guard let home = pit.floor.home else { return }
        Task {
            var sent: FloorMessage?
            await pit.floor.attempt {
                do { sent = try await home.send(line.message.body, to: id) } catch Server.Failure.refused where pit.floor.chats?.first(where: { $0.id == id })?.group == false { closed = true }
            }
            guard let i = lines?.firstIndex(where: { $0.id == line.id }) else { return }
            if let sent {
                lines![i].state = .sent
                if !lines!.contains(where: { $0.id != line.id && $0.message.id == sent.id }) { lines![i].message = sent }
                pit.floor.saw(sent, in: id)
            } else if lines![i].state == .sending {
                lines![i].state = .failed
            }
        }
    }
}

/// One person is a chat. More is a group with a name.
struct NewChatPage: View {
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var people: [FloorPerson]?
    @State private var chosen: [FloorPerson] = []
    @State private var naming = false
    @State private var title = ""
    @State private var working = false

    var body: some View {
        Asking(left: "New chat", back: naming ? { naming = false } : nil, cancel: leave, phrases: phrases, largest: 72) {
            if naming {
                Tray(question: "What’s the group called?") {
                    Typing(label: "The group’s name", text: $title, limit: 40)
                    Main(label: "Open the group", action: start).disabled(title.trimmed.isEmpty || working).padding(.vertical, 12)
                }
            } else {
                Tray(question: people?.isEmpty == true ? "Nobody yet. Chats open when two people follow each other." : "People I follow who follow me back.") {
                    ScrollView {
                        VStack(spacing: 0) { ForEach(people ?? []) { person in choice(person) } }
                    }
                    .frame(maxHeight: 290).fixedSize(horizontal: false, vertical: true)
                    if people?.isEmpty == true {
                        Main(label: "Find someone") { leave(); pit.floor.open(.people) }.padding(.vertical, 12)
                    } else {
                        Main(label: chosen.count > 1 ? "Name the group" : chosen.first.map { "Write to \($0.name)" } ?? "Who with?") { if chosen.count > 1 { naming = true } else { start() } }
                            .disabled(chosen.isEmpty || working).padding(.vertical, 12)
                    }
                }
            }
        }
        .modifier(Settles(by: 0))
        .task { if let home = pit.floor.home { await pit.floor.attempt { people = try await home.people("", .mutual) } } }
    }

    private var phrases: [Phrase] {
        if naming { return [.app("We’re"), title.trimmed.isEmpty ? .blank : .mine(title.trimmed.ended)] }
        return [.app("I’m talking to"), chosen.isEmpty ? .blank : .mine(chosen.map(\.name).formatted(.list(type: .and)) + ".")]
    }

    private func choice(_ person: FloorPerson) -> some View {
        let on = chosen.contains { $0.id == person.id }
        return Button { if on { chosen.removeAll { $0.id == person.id } } else { chosen.append(person) } } label: {
            HStack(spacing: 12) {
                Photo(name: person.name, address: person.photo, size: 40, ink: .panelInk, paper: .panel)
                Text(person.name).font(on ? .pitBold(36) : .custom(PitFont.regular, fixedSize: 36)).tracking(-0.9).lineLimit(1).minimumScaleFactor(0.6)
                Spacer()
                if on { Image(systemName: "checkmark").font(.system(size: 22, weight: .bold)).accessibilityHidden(true) }
            }
            .frame(minHeight: 56).contentShape(Rectangle())
        }
        .buttonStyle(Pressed()).accessibilityLabel(person.name).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func start() {
        guard let home = pit.floor.home, !working, let first = chosen.first else { return }
        working = true
        Task {
            await pit.floor.attempt {
                let chat = chosen.count > 1 ? try await home.group(title.trimmed, chosen.map(\.id)) : try await home.chat(with: first.id)
                await pit.floor.load(.chats)
                pit.floor.scope = .chats
                leave()
                pit.floor.open(.chat(chat))
            }
            working = false
        }
    }
}
