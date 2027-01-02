import SwiftUI

/// Every chat, newest first. Bold means it hasn't been read.
struct ChatList: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let floor = pit.floor
        ScrollView {
            VStack(spacing: 12) {
                if let chats = floor.chats {
                    Block {
                        if chats.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("No chats yet").font(.pitButton(20))
                                Text("I can write to people I follow who follow me back.").font(
                                    .custom(PitFont.regular, size: 18, relativeTo: .body)
                                ).fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(14)
                        }
                        ForEach(chats) { chat in
                            if chat.id != chats.first?.id { Hair() }
                            ChatRow(chat: chat)
                        }
                    }
                }
            }
            .padding(.top, 12)
        }
        .background(Color.ground)
        .contentMargins(.bottom, 130, for: .scrollContent)
        .refreshable { await floor.loadChats() }
        // Keeps up while it is being looked at.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                if !Task.isCancelled, floor.path.isEmpty { await floor.loadChats() }
            }
        }
        .transition(.opacity)
    }
}

/// A chat's face and name, the same size in the list and on its own page, so it can travel between them.
private struct ChatName: View {
    let chat: FloorChat?
    var body: some View {
        HStack(spacing: 12) {
            if let chat {
                if chat.group, chat.people.count > 1 {
                    // Two of the people in it.
                    ZStack {
                        Photo(name: chat.people[0].name, address: chat.people[0].photo, size: 29).frame(
                            width: 44,
                            height: 44,
                            alignment: .topLeading
                        )
                        Photo(name: chat.people[1].name, address: chat.people[1].photo, size: 29).padding(2).background(
                            Color.card
                        ).padding(-2).frame(width: 44, height: 44, alignment: .bottomTrailing)
                    }
                } else {
                    Photo(name: chat.name, address: chat.photo, size: 44)
                }
                Text(chat.name).font(.pitButton(19)).tracking(-0.2).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .frame(minHeight: 44)
    }
}

private struct ChatRow: View {
    let chat: FloorChat
    @Environment(\.dynamicTypeSize) private var type
    @Environment(Pit.self) private var pit
    @State private var place = CGPoint.zero

    var body: some View {
        let floor = pit.floor, new = floor.isNew(chat), key = AnyHashable(chat.id)
        Button {
            floor.open(.chat(chat.id), lifting: key, from: place)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    ChatName(chat: chat)
                        .onGeometryChange(for: CGPoint.self) {
                            $0.frame(in: .global).origin
                        } action: {
                            place = $0
                        }
                        .opacity(floor.isLifted(key) ? 0 : 1)
                    Spacer(minLength: 12)
                    Text(chat.at.onTheFloor).font(.pitLabel(14)).foregroundStyle(Color.soft)
                }
                beginning(isNew: new)
                    .padding(.leading, 56)
            }
            .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(chat.name), \(new ? "new, " : "")\(line)")
        .accessibilityAddTraits(.isButton)
    }

    /// The last thing said. At the largest text sizes "New" goes under it, so the words keep the whole width.
    private func beginning(isNew: Bool) -> some View {
        let isLarge = type.isAccessibilitySize
        let layout =
            isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Text(line)
                .font(isNew ? .pitButton(16) : .custom(PitFont.regular, size: 16, relativeTo: .body))
                .foregroundStyle(isNew ? Color.ink : Color.soft)
                .lineLimit(isLarge ? 2 : 1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if isNew {
                Text("New")
                    .font(.pitButton(13)).foregroundStyle(Color.onInk)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Color.on)
            }
        }
    }

    private var line: String {
        guard let last = chat.last else { return "Nothing written yet" }
        let said = CallWords.short(last.body), mine = last.by == pit.floor.me?.id
        if CallWords.isCall(last.body) { return "\(mine ? "I" : last.name) \(said)" }
        return mine ? "Me: \(said)" : chat.group ? "\(last.name): \(said)" : said
    }
}

/// One chat. My words come out of the panel where I typed them.
struct ChatView: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @Environment(\.stop) private var stop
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
            HStack(alignment: .center, spacing: 4) {
                Button(action: leave) {
                    Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold)).frame(
                        width: 32,
                        height: 44,
                        alignment: .leading
                    ).contentShape(Rectangle())
                }
                .buttonStyle(Pressed()).accessibilityLabel("Back to \(floor.under(stop))").modifier(Settles(by: 0))
                Button {
                    if let chat, !chat.group, let who = chat.people.first { floor.open(.person(who.id)) }
                } label: {
                    ChatName(chat: chat).modifier(Lead())
                }
                .buttonStyle(Pressed()).disabled(chat?.group != false)
                Spacer(minLength: 12)
                if let chat, pit.calls.canCall {
                    Button {
                        call(chat)
                    } label: {
                        SymbolPicture(symbol: .call).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(Pressed()).accessibilityLabel("Call \(chat.name)").modifier(Settles(by: 0))
                }
                if let chat, chat.group, !chat.mine {
                    MoreMenu { Button("Leave the group", role: .destructive) { leaving = true } }.modifier(
                        Settles(by: 0)
                    )
                }
            }
            .padding(.leading, 18).padding(.trailing, 24).padding(.vertical, 6)
            if let chat, chat.group {
                Text((chat.people.map(\.name) + ["me"]).formatted(.list(type: .and))).lineLimit(2).frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
                .font(.pitLabel(15)).foregroundStyle(Color.soft).padding(.horizontal, 24).padding(
                    .bottom,
                    pit.calls.canCall ? 0 : 8
                ).modifier(Settles(by: 0))
                .confirmationDialog("Leave \(chat.name)?", isPresented: $leaving, titleVisibility: .visible) {
                    Button("Leave it", role: .destructive) {
                        Task { if let me = floor.me, await floor.part(chat, from: me.id) { leave() } }
                    }
                } message: {
                    Text("I won’t see what they write after that.")
                }
                if pit.calls.canCall {
                    Button("Notes we share") { floor.open(.notes(id)) }
                        .font(.pitButton(17)).buttonStyle(Reach())
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).modifier(
                            Settles(by: 0)
                        )
                }
            }
            Hair().modifier(Settles(by: 0))
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 6) {
                        if lines?.isEmpty == true {
                            Text("Nothing written yet.").font(.pitLabel(16)).foregroundStyle(Color.soft).padding(
                                .vertical,
                                20
                            )
                        }
                        ForEach(Array((lines ?? []).enumerated()), id: \.element.id) { i, line in
                            row(line, after: i > 0 ? lines![i - 1] : nil, in: chat?.group == true ? chat : nil)
                                .transition(
                                    still
                                        ? .opacity
                                        : line.message.by == floor.me?.id
                                            ? .offset(y: 90) : .offset(y: 14).combined(with: .opacity)
                                )
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                }
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                .modifier(Settles())
                .modifier(Grounded())
                .onChange(of: lines?.last?.id) { old, _ in
                    if old != nil { withAnimation(.settle) { scroll.scrollTo("end", anchor: .bottom) } }
                }
            }
            FloorTray(tabs: false, room: 10) {
                if closed {
                    Text("We can’t write to each other unless we both follow each other.").font(.pitButton(20))
                        .fixedSize(horizontal: false, vertical: true).padding(.bottom, 14)
                } else {
                    HStack(alignment: .bottom, spacing: 10) {
                        TextField(
                            "",
                            text: $text,
                            prompt: Text(chat.map { "Message \($0.name)" } ?? "Message").foregroundStyle(Color.soft),
                            axis: .vertical
                        )
                        .lineLimit(1...5).font(.custom(PitFont.regular, size: 18, relativeTo: .body)).foregroundStyle(
                            Color.ink
                        ).tint(.mark)
                        .onChange(of: text) { _, new in if new.count > 2000 { text = String(new.prefix(2000)) } }
                        .padding(.horizontal, 14).padding(.vertical, 11).frame(minHeight: 48)
                        .background(Color.card).overlay {
                            Rectangle().strokeBorder(Color.panelLine, lineWidth: 1).allowsHitTesting(false)
                        }
                        .accessibilityLabel(chat.map { "Message \($0.name)" } ?? "Message")
                        Button(action: send) {
                            // The same size and padding as the field, so the two stay level at every text size.
                            Text("Send").font(.pitButton(18)).lineLimit(1).padding(.horizontal, 18).padding(
                                .vertical,
                                11
                            ).frame(minHeight: 48).foregroundStyle(Color.buttonInk).background(Color.button)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(Pressed()).disabled(text.trimmed.isEmpty).opacity(text.trimmed.isEmpty ? 0.35 : 1)
                    }
                    .padding(.horizontal, -12).padding(.bottom, 10)
                }
            }
        }
        .task(id: chat?.id) {
            guard let chat, !chat.group, let other = chat.people.first else { return }
            if let person = try? await floor.service?.person(other.id) { closed = !person.canWrite }
        }
        .task {
            if floor.chats?.contains(where: { $0.id == id }) != true { await floor.loadChats() }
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
            if pause {
                Text(
                    message.at.onTheFloor == message.at.formatted(date: .omitted, time: .shortened)
                        ? message.at.onTheFloor
                        : "\(message.at.onTheFloor), \(message.at.formatted(date: .omitted, time: .shortened))"
                ).font(.pitLabel(14)).foregroundStyle(Color.soft).padding(.vertical, 8)
            }
            if CallWords.isCall(message.body) {
                // Tapping joins while it's going on, and calls back after.
                Button {
                    if let chat = pit.floor.chats?.first(where: { $0.id == id }) { call(chat) }
                } label: {
                    Text(mine ? "I started a call" : "\(message.name) started a call").font(.pitButton(17)).frame(
                        maxWidth: .infinity,
                        minHeight: 44
                    ).contentShape(Rectangle())
                }
                .buttonStyle(Pressed()).disabled(!pit.calls.canCall).accessibilityHint("Joins it, or calls back")
            } else if let notes = CallWords.notes(in: message.body) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(mine ? "My notes from the call" : "\(message.name)’s notes from the call").font(.pitButton(15))
                    Text(notes).font(.custom(PitFont.regular, size: 22, relativeTo: .body)).tracking(-0.3)
                        .multilineTextAlignment(.leading)
                }
                .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Hair() }.overlay(alignment: .bottom) { Hair() }
                .padding(.leading, 24).padding(.trailing, 20).padding(.vertical, 6)
                .accessibilityElement(children: .combine)
            } else if mine {
                HStack(spacing: 0) {
                    Spacer(minLength: 64)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(message.body).font(.custom(PitFont.regular, size: 18, relativeTo: .body))
                            .multilineTextAlignment(.leading)
                            .padding(.horizontal, 14).padding(.vertical, 10).foregroundStyle(Color.saidInk).background(
                                Color.said
                            )
                        if line.state == .failed {
                            Button("Not sent. Try again") { again(line) }.font(.pitButton(15)).buttonStyle(Reach())
                        }
                    }
                }
                .padding(.trailing, 12)
                .accessibilityElement(children: line.state == .failed ? .contain : .ignore)
                .accessibilityLabel("Me: \(message.body)")
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    if let group, pause || after?.message.by != message.by {
                        HStack(spacing: 8) {
                            Photo(
                                name: message.name,
                                address: group.people.first { $0.id == message.by }?.photo,
                                size: 28
                            )
                            Text(message.name).font(.pitButton(15))
                        }
                        .padding(.top, 6)
                    }
                    Button {
                        withAnimation(.settle) { open = open == line.id ? nil : line.id }
                    } label: {
                        Text(message.body).font(.custom(PitFont.regular, size: 18, relativeTo: .body))
                            .multilineTextAlignment(.leading)
                            .padding(.horizontal, 14).padding(.vertical, 10).background(Color.card)
                            .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1) }.contentShape(Rectangle())
                    }
                    .buttonStyle(Pressed()).accessibilityLabel("\(message.name): \(message.body)").accessibilityHint(
                        "Shows a way to report it"
                    )
                    if open == line.id {
                        Button("Report") {
                            open = nil
                            pit.floor.open(.report(Reported(.message, message.id, by: message.by, name: message.name)))
                        }.font(.pitButton(17)).buttonStyle(Reach()).transition(.opacity)
                    }
                }
                .padding(.leading, 12).padding(.trailing, 64).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func call(_ chat: FloorChat) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        Task {
            await pit.calls.start(
                Room(
                    id: chat.id,
                    name: chat.name,
                    isGroup: chat.group,
                    other: chat.group ? nil : chat.people.first?.id.key,
                    names: Dictionary(chat.people.map { ($0.id.key, $0.name) }, uniquingKeysWith: { a, _ in a }),
                    photos: Dictionary(
                        chat.people.compactMap { who in who.photo.map { (who.id.key, $0) } },
                        uniquingKeysWith: { a, _ in a }
                    )
                )
            )
        }
    }

    // MARK: Keeping up

    private func load() async {
        guard let service = pit.floor.service else { return }
        do {
            let first = lines == nil
            let new = try await service.messages(in: id, since: lines?.last { $0.state == .sent }?.message.at)
            if first { lines = new.map { Line(id: $0.id, message: $0) } } else { withAnimation(.settle) { take(new) } }
            if let last = new.last { pit.floor.saw(last, in: id) }
        } catch is CancellationError {} catch {
            // Said once, not every three seconds.
            if lines == nil {
                lines = []
                pit.floor.problem = Floor.words(for: error)
            }
        }
    }

    private func take(_ new: [FloorMessage]) {
        for message in new where lines?.contains(where: { $0.message.id == message.id }) == false {
            // It was sent from here, and this answer came first.
            if let i = lines?.firstIndex(where: {
                $0.state == .sending && $0.message.by == message.by && $0.message.body == message.body
            }) {
                lines![i].message = message
                lines![i].state = .sent
            } else {
                lines?.append(Line(id: message.id, message: message))
            }
        }
    }

    private func send() {
        let words = text.trimmed
        guard !words.isEmpty, lines != nil, let me = pit.floor.me else { return }
        text = ""
        let line = Line(
            id: UUID(),
            message: FloorMessage(id: UUID(), by: me.id, name: me.name, body: words, at: Clock.now),
            state: .sending
        )
        withAnimation(.settle) { lines!.append(line) }
        deliver(line)
    }

    private func again(_ line: Line) {
        guard let i = lines?.firstIndex(where: { $0.id == line.id }) else { return }
        lines![i].state = .sending
        deliver(line)
    }

    private func deliver(_ line: Line) {
        guard let service = pit.floor.service else { return }
        Task {
            var sent: FloorMessage?
            await pit.floor.attempt {
                do { sent = try await service.send(line.message.body, to: id) } catch FloorProblem.notAllowed
                    where pit.floor.chats?.first(where: { $0.id == id })?.group == false
                { closed = true }
            }
            guard let i = lines?.firstIndex(where: { $0.id == line.id }) else { return }
            if let sent {
                lines![i].state = .sent
                if !lines!.contains(where: { $0.id != line.id && $0.message.id == sent.id }) {
                    lines![i].message = sent
                }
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
        Asking(left: "New chat", back: naming ? { naming = false } : nil, cancel: leave, phrases: phrases, largest: 72)
        {
            if naming {
                Tray(question: "What’s the group called?") {
                    FloorTyping(label: "The group’s name", text: $title, limit: 40)
                    Main(label: "Open the group", action: start).disabled(title.trimmed.isEmpty || working).padding(
                        .vertical,
                        12
                    )
                }
            } else {
                Tray(
                    question: people?.isEmpty == true
                        ? "Nobody yet. Chats open when two people follow each other."
                        : "People I follow who follow me back."
                ) {
                    ScrollView {
                        VStack(spacing: 0) { ForEach(people ?? []) { person in choice(person) } }
                    }
                    .frame(maxHeight: 290).fixedSize(horizontal: false, vertical: true)
                    if people?.isEmpty == true {
                        Main(label: "Find someone") {
                            leave()
                            pit.floor.open(.people)
                        }.padding(.vertical, 12)
                    } else {
                        Main(
                            label: chosen.count > 1
                                ? "Name the group" : chosen.first.map { "Write to \($0.name)" } ?? "Who with?"
                        ) { if chosen.count > 1 { naming = true } else { start() } }
                        .disabled(chosen.isEmpty || working).padding(.vertical, 12)
                    }
                }
            }
        }
        .modifier(Settles(by: 0))
        .task {
            if let service = pit.floor.service {
                await pit.floor.attempt { people = try await service.people("", .mutual) }
            }
        }
    }

    private var phrases: [Phrase] {
        if naming { return [.app("We’re"), title.trimmed.isEmpty ? .blank : .mine(title.trimmed.ended)] }
        return [
            .app("I’m talking to"),
            chosen.isEmpty ? .blank : .mine(chosen.map(\.name).formatted(.list(type: .and)) + "."),
        ]
    }

    private func choice(_ person: FloorPerson) -> some View {
        let on = chosen.contains { $0.id == person.id }
        return Button {
            if on { chosen.removeAll { $0.id == person.id } } else { chosen.append(person) }
        } label: {
            HStack(spacing: 12) {
                Photo(name: person.name, address: person.photo, size: 40, ink: .panelInk, paper: .panel)
                Text(person.name).font(on ? .pitBold(36) : .custom(PitFont.regular, fixedSize: 36)).tracking(-0.9)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Spacer()
                if on {
                    Image(systemName: "checkmark").font(.system(size: 22, weight: .bold)).accessibilityHidden(true)
                }
            }
            .frame(minHeight: 56).contentShape(Rectangle())
        }
        .buttonStyle(Pressed()).accessibilityLabel(person.name).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func start() {
        guard let service = pit.floor.service, !working, let first = chosen.first else { return }
        working = true
        Task {
            await pit.floor.attempt {
                let chat =
                    chosen.count > 1
                    ? try await service.group(title.trimmed, chosen.map(\.id)) : try await service.chat(with: first.id)
                await pit.floor.loadChats()
                leave()
                pit.floor.open(.chat(chat))
            }
            working = false
        }
    }
}
