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
        let floor = pit.floor, item = floor.items[ref], mine = item?.by == floor.me?.id
        VStack(spacing: 0) {
            FloorTop(aside: item == nil || gone ? nil : !mine ? "Report" : ref.kind == .trade ? "Stop sharing" : "Take it down") {
                if mine { removing = true } else if let item { floor.open(.report(Reported(item))) }
            }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 0) {
                        if gone {
                            Words([.app("This"), .mine("isn’t here"), .app("any more.")], size: 60).padding(.leading, 24).padding(.trailing, 20)
                        } else if let item {
                            FloorRow(item: item, opens: false).modifier(Lead()).padding(.top, 12)
                        }
                        VStack(spacing: 0) {
                            ForEach(FloorThread.order(replies ?? [])) { reply in
                                row(reply).id(reply.id).transition(.offset(y: 60).combined(with: .opacity))
                            }
                            if replies?.isEmpty == true, !gone {
                                Words([.app(mine ? "Nobody has said anything yet." : "Nobody has said anything yet. What would you tell \(item?.name ?? "them")?")], size: 18).padding(14)
                            }
                        }
                        .background(Color.card)
                        .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1).allowsHitTesting(false).accessibilityHidden(true) }
                        .padding(.horizontal, 12).padding(.top, 12)
                        .opacity(replies == nil || gone ? 0 : 1)
                        .modifier(Settles())
                    }
                    .padding(.bottom, 20)
                }
                .background { Color.ground.modifier(Settles(by: 0)) }
                .onChange(of: replies?.count) { old, new in
                    if let old, let new, new > old, let last = replies?.last { withAnimation(.settle) { scroll.scrollTo(last.id, anchor: .bottom) } }
                }
            }
            FloorTray(tabs: !writing) {
                if writing {
                    FloorTyping(label: under == nil ? "What do you want to say?" : "Answer \(under!.name)", text: $text)
                    HStack(spacing: 20) {
                        Plain(label: "Cancel") { writing = false; text = "" }
                        Main(label: "Reply", action: send).disabled(working || text.trimmed.isEmpty)
                    }
                    .padding(.vertical, 10)
                } else if let item, !gone {
                    HStack(spacing: 12) {
                        Main(label: "Reply") { under = nil; writing = true }
                        if item.kind == .trade, !mine { FillButton(label: "Call it out", on: false, ink: .panelInk, paper: .panel, size: 21, height: 58, wide: true) { floor.open(.callOut(trade: item.id, name: item.name)) } }
                    }
                    .padding(.bottom, 10)
                    Rule(faint: true)
                }
            }
        }
        // Comes back after a callout too, to show it.
        .task(id: floor.path.last?.page) { if floor.path.last?.page == .item(ref) { await load() } }
        .confirmationDialog(ref.kind == .trade ? "Stop sharing this trade?" : "Take this down?", isPresented: $removing, titleVisibility: .visible) {
            Button(ref.kind == .trade ? "Stop sharing" : "Take it down", role: .destructive) { remove() }
        } message: { Text(ref.kind == .trade ? "It stays in my own log." : "The replies go too.") }
    }

    private func row(_ reply: FloorReply) -> some View {
        let mine = reply.by == pit.floor.me?.id
        return VStack(alignment: .leading, spacing: 0) {
            Button { pit.floor.open(.person(reply.by)) } label: { Byline(name: reply.name, photo: reply.photo, at: reply.at, size: 28).padding(.top, 10).padding(.bottom, 6) }.buttonStyle(Pressed())
            Button { withAnimation(.settle) { open = open == reply.id ? nil : reply.id } } label: {
                Words(reply.sentence, size: 19).contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            .accessibilityHint(open == reply.id ? "Hides what I can do with it" : "Shows what I can do with it")
            if open == reply.id {
                HStack(spacing: 24) {
                    if reply.kind == .callout { Button("Answer") { under = reply; writing = true; open = nil }.buttonStyle(Reach()) }
                    if mine { Button("Take it back") { takeBack(reply) }.buttonStyle(Reach()) } else { Button("Report") { open = nil; pit.floor.open(.report(Reported(reply))) }.buttonStyle(Reach()) }
                }
                .font(.pitButton(17)).transition(.opacity)
            }
        }
        .padding(.leading, reply.under == nil ? 14 : 38).padding(.trailing, 14).padding(.bottom, 12)
        .overlay(alignment: .top) { if reply.id != replies?.first?.id { Hair().padding(.leading, reply.under == nil ? 0 : 38) } }
        .foregroundStyle(Color.ink)
    }

    private func load() async {
        do {
            let thread = try await pit.floor.thread(ref)
            gone = thread == nil
            withAnimation(.settle) { replies = thread?.replies ?? [] }
        } catch is CancellationError {} catch { pit.floor.problem = Floor.words(for: error) }
    }

    private func send() {
        let words = text.trimmed, under = under
        guard !words.isEmpty, !working, let home = pit.floor.home else { return }
        working = true
        Task {
            let sent = await pit.floor.attempt {
                if let under { try await home.answer(callout: under.under ?? under.id, words) } else { try await home.reply(to: ref, words) }
            }
            working = false
            if sent { text = ""; writing = false; await load() }
        }
    }

    private func takeBack(_ reply: FloorReply) {
        guard let home = pit.floor.home else { return }
        Task { if await pit.floor.attempt({ try await home.remove(reply) }) { await load() } }
    }

    private func remove() {
        guard let home = pit.floor.home else { return }
        Task { if await pit.floor.attempt({ try await home.remove(ref) }) { pit.floor.drop(ref); leave() } }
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
        Asking(left: "", back: what == nil ? nil : { what = nil }, cancel: leave, phrases: phrases, largest: what == nil ? 76 : 60) {
            if let what {
                Tray(question: "Say why, if you want to.") {
                    FloorTyping(label: "Because", text: $because, limit: 300)
                    Main(label: because.trimmed.isEmpty ? "Leave it at that" : "Say it") { send(what) }.disabled(working).padding(.vertical, 12)
                }
            } else {
                Tray(question: "About the trade, not the trader.") {
                    ForEach(Callout.allCases, id: \.self) { option in Answer(label: option.label, size: 31, height: 47) { what = option } }
                }
            }
        }
        .modifier(Settles(by: 0))
    }

    private var phrases: [Phrase] {
        guard let what else { return [.app("\(name), I call this"), .blank] }
        return [.app("\(name), I call this"), .mine(what.label + ".")] + (because.trimmed.isEmpty ? [] : [.mine(because)])
    }

    private func send(_ what: Callout) {
        guard let home = pit.floor.home, !working else { return }
        working = true
        Task {
            if await pit.floor.attempt({ try await home.callOut(trade: trade, what, because.trimmed) }) { leave() }
            working = false
        }
    }
}
