import SwiftUI

/// Typing on the panel, as many lines as it takes.
struct FloorTyping: View {
    let label: String
    @Binding var text: String
    var limit = 500
    var size: CGFloat = 26
    var focus = true
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $text, prompt: Text(label).foregroundStyle(Color.panelInk.opacity(0.8)), axis: .vertical)
            .lineLimit(1...4)
            .font(.pitBold(size)).tint(.panelInk)
            .focused($focused)
            .onChange(of: text) { _, new in if new.count > limit { text = String(new.prefix(limit)) } }
            .frame(minHeight: 50)
            .overlay(alignment: .bottom) { Rectangle().frame(height: 2).accessibilityHidden(true) }
            .accessibilityLabel(label)
            .onAppear { if focus { focused = true } }
    }
}

/// One trade or post, and what people said about it.
struct ItemPage: View {
    let ref: FloorItem.Ref
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var replies: [FloorReply]?
    @State private var gone = false
    @State private var writing = false
    /// Nil answers the trade or post itself.
    @State private var under: FloorReply?
    @State private var text = ""
    @State private var open: UUID?
    @State private var working = false
    @State private var removing = false

    var body: some View {
        let floor = pit.floor
        let item = floor.items[ref]
        let mine = item?.by == floor.me?.id
        VStack(spacing: 0) {
            FloorBar(more: item != nil && !gone) {
                if let item {
                    if mine {
                        Button(ref.kind == .trade ? "Stop sharing" : "Take it down", role: .destructive) {
                            removing = true
                        }
                    } else {
                        Button("Report") { floor.open(.report(Reported(item))) }
                    }
                }
            }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 12) {
                        if gone {
                            Words([.app("This"), .mine("isn’t here"), .app("any more.")], size: 40).padding(
                                .leading,
                                24
                            ).padding(.trailing, 20)
                        } else if let item {
                            FloorRow(
                                item: item,
                                opens: false,
                                callOut: item.kind == .trade && !mine
                                    ? { floor.open(.callOut(trade: item.id, name: item.name)) } : nil
                            ).modifier(Lead())
                        }
                        VStack(spacing: 12) {
                            if let replies, !gone {
                                let first = replies.filter { $0.under == nil }
                                BlockTitle(
                                    title: first.isEmpty
                                        ? "No replies yet" : first.count == 1 ? "1 reply" : "\(first.count) replies"
                                )
                                ForEach(first) { reply in
                                    Block {
                                        row(reply)
                                        ForEach(replies.filter { $0.under == reply.id }) { answer in
                                            row(answer)
                                                .overlay(alignment: .leading) {
                                                    Color.line.frame(width: 1).accessibilityHidden(true)
                                                }
                                                .overlay(alignment: .top) { Hair() }
                                                .padding(.leading, 28)
                                                .transition(.opacity)
                                        }
                                    }
                                    .id(reply.id).transition(.offset(y: 60).combined(with: .opacity))
                                }
                            }
                        }
                        .modifier(Settles())
                    }
                    .padding(.top, 12).padding(.bottom, 20)
                }
                .modifier(Grounded())
                .onChange(of: replies?.count) { old, new in
                    if let old, let new, new > old, let last = replies?.last {
                        withAnimation(.settle) { scroll.scrollTo(last.under ?? last.id, anchor: .bottom) }
                    }
                }
            }
            FloorTray(tabs: !writing, room: writing ? 16 : 6) {
                if writing {
                    FloorTyping(label: under == nil ? "What do you want to say?" : "Answer \(under!.name)", text: $text)
                    HStack(spacing: 20) {
                        Plain(label: "Cancel") {
                            writing = false
                            text = ""
                        }
                        Main(label: "Reply", action: send).disabled(working || text.trimmed.isEmpty)
                    }
                    .padding(.vertical, 10)
                } else if item != nil, !gone {
                    BottomAction(label: "Reply") {
                        under = nil
                        writing = true
                    }
                    Color.panelLine.frame(height: 1)
                }
            }
        }
        // Comes back after a callout too, to show it.
        .task(id: floor.path.last?.page) { if floor.path.last?.page == .item(ref) { await load() } }
        .confirmationDialog(
            ref.kind == .trade ? "Stop sharing this trade?" : "Take this down?",
            isPresented: $removing,
            titleVisibility: .visible
        ) {
            Button(ref.kind == .trade ? "Stop sharing" : "Take it down", role: .destructive) { remove() }
        } message: {
            Text(ref.kind == .trade ? "It stays in my own log." : "The replies go too.")
        }
    }

    private func row(_ reply: FloorReply) -> some View {
        let mine = reply.by == pit.floor.me?.id
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                pit.floor.open(.person(reply.by))
            } label: {
                Byline(name: reply.name, photo: reply.photo, at: reply.at, size: 36).padding(.top, 11).padding(
                    .bottom,
                    8
                )
            }.buttonStyle(Pressed())
            Button {
                withAnimation(.settle) { open = open == reply.id ? nil : reply.id }
            } label: {
                words(reply).font(.custom(PitFont.regular, size: 18, relativeTo: .body)).tracking(-0.1)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            .accessibilityHint(open == reply.id ? "Hides what I can do with it" : "Shows what I can do with it")
            if open == reply.id {
                HStack(spacing: 24) {
                    if reply.kind == .callout {
                        Button("Answer") {
                            under = reply
                            writing = true
                            open = nil
                        }.buttonStyle(Reach())
                    }
                    if mine {
                        Button("Take it back") { takeBack(reply) }.buttonStyle(Reach())
                    } else {
                        Button("Report") {
                            open = nil
                            pit.floor.open(.report(Reported(reply)))
                        }.buttonStyle(Reach())
                    }
                }
                .font(.pitButton(17)).transition(.opacity)
            }
        }
        .padding(.horizontal, 14).padding(.bottom, 14)
        .foregroundStyle(Color.ink)
    }

    /// "Called it an emotional trade. The level was right there."
    private func words(_ reply: FloorReply) -> Text {
        guard reply.kind == .callout else { return Text(reply.body) }
        return Text("Called it \(Callout(key: reply.reason).label).").font(.pitButton(18))
            + Text(reply.body.isEmpty ? "" : " " + reply.body)
    }

    private func load() async {
        do {
            let thread = try await pit.floor.thread(ref)
            gone = thread == nil
            withAnimation(.settle) { replies = thread?.replies ?? [] }
        } catch is CancellationError {} catch { pit.floor.problem = Floor.words(for: error) }
    }

    private func send() {
        let words = text.trimmed
        let under = under
        guard !words.isEmpty, !working, let service = pit.floor.service else { return }
        working = true
        Task {
            let sent = await pit.floor.attempt {
                if let under {
                    try await service.answer(callout: under.under ?? under.id, words)
                } else {
                    try await service.reply(to: ref, words)
                }
            }
            working = false
            if sent {
                text = ""
                writing = false
                await load()
            }
        }
    }

    private func takeBack(_ reply: FloorReply) {
        guard let service = pit.floor.service else { return }
        Task { if await pit.floor.attempt({ try await service.remove(reply) }) { await load() } }
    }

    private func remove() {
        guard let service = pit.floor.service else { return }
        Task {
            if await pit.floor.attempt({ try await service.remove(ref) }) {
                pit.floor.drop(ref)
                leave()
            }
        }
    }
}

extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }

/// Calling a trade out is finishing a sentence.
struct CallOutPage: View {
    let trade: UUID
    let name: String
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var what: Callout?
    @State private var because = ""
    @State private var working = false

    var body: some View {
        Asking(
            left: "",
            back: what == nil ? nil : { what = nil },
            cancel: leave,
            phrases: phrases,
            largest: what == nil ? 76 : 60
        ) {
            if let what {
                Tray(question: "Say why, if you want to.") {
                    FloorTyping(label: "Because", text: $because, limit: 300)
                    Main(label: because.trimmed.isEmpty ? "Leave it at that" : "Say it") { send(what) }.disabled(
                        working
                    ).padding(.vertical, 12)
                }
            } else {
                Tray(question: "About the trade, not the trader.") {
                    ForEach(Callout.allCases, id: \.self) { option in
                        Answer(label: option.label, size: 31, height: 47) { what = option }
                    }
                }
            }
        }
        .modifier(Settles(by: 0))
    }

    private var phrases: [Phrase] {
        guard let what else { return [.app("\(name), I call this"), .blank] }
        return [.app("\(name), I call this"), .mine(what.label + ".")]
            + (because.trimmed.isEmpty ? [] : [.mine(because)])
    }

    private func send(_ what: Callout) {
        guard let service = pit.floor.service, !working else { return }
        working = true
        Task {
            if await pit.floor.attempt({ try await service.callOut(trade: trade, what, because.trimmed) }) { leave() }
            working = false
        }
    }
}
