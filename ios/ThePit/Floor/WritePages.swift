import PhotosUI
import SwiftUI

/// Saying something to everyone. It is typed where it will be read: straight onto the page, in the same thin words.
struct WritePage: View {
    private static let most = 500
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var text = ""
    @State private var picked: PhotosPickerItem?
    @State private var picture: Data?
    @State private var working = false
    @FocusState private var typing: Bool
    @ScaledMetric(relativeTo: .body) private var larger: CGFloat = 1

    private var ready: Bool { !working && (!text.trimmed.isEmpty || picture != nil) }
    /// A little smaller with every word, so it never jumps from one size to the next.
    private var size: CGFloat { max(20, 30 * (60 / CGFloat(max(60, text.count))).squareRoot()) * min(larger, 1.6) }

    var body: some View {
        VStack(spacing: 0) {
            TopBar(left: "To everyone on the Floor") { Button("Cancel", action: leave).buttonStyle(Reach(.trailing)) }
                .modifier(Settles(by: 0))
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField(
                        "",
                        text: $text,
                        prompt: Text("What happened?").foregroundStyle(Color.soft),
                        axis: .vertical
                    )
                    .font(.custom(PitFont.regular, fixedSize: size)).tint(.mark)
                    .focused($typing)
                    .onChange(of: text) { _, new in if new.count > Self.most { text = String(new.prefix(Self.most)) } }
                    .frame(minHeight: 76, alignment: .topLeading)
                    .accessibilityLabel("What happened?")
                    if let picture, let image = UIImage(data: picture) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity).accessibilityLabel(
                            "My picture"
                        )
                        .padding(.leading, -24).padding(.trailing, -20).transition(.opacity)
                    }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
            }
            .contentShape(Rectangle())
            .onTapGesture { typing = true }
            .modifier(Settles(by: 0))
            FloorTray(tabs: false) {
                if text.count > Self.most - 60 {
                    Text("\((Self.most - text.count).of("letter")) left").font(.pitLabel(15)).monospacedDigit().padding(
                        .bottom,
                        8
                    )
                }
                HStack(spacing: 20) {
                    if picture == nil {
                        PhotosPicker(selection: $picked, matching: .images) {
                            Text("Add a picture").font(.pitButton(20)).lineLimit(1).frame(minHeight: 50).contentShape(
                                Rectangle()
                            )
                        }
                    } else {
                        Plain(label: "Take it off") { withAnimation(.settle) { picture = nil } }
                    }
                    Main(label: working ? "Posting" : "Post it", action: post).disabled(!ready)
                }
                .padding(.bottom, 12)
            }
        }
        .onAppear { typing = true }
        .task(id: picked) {
            guard let picked else { return }
            if let data = try? await picked.loadTransferable(type: Data.self),
                let small = UIImage(data: data)?.smaller(1600)
            {
                withAnimation(.settle) { picture = small }
            } else {
                pit.floor.problem = "That picture couldn’t be read. Try another one."
            }
            self.picked = nil
        }
    }

    private func post() {
        guard ready, let service = pit.floor.service else { return }
        working = true
        Task {
            if await pit.floor.attempt({ try await service.post(text.trimmed, picture: picture) }) {
                pit.floor.scope = .everyone
                leave()
                await pit.floor.arrive()
            }
            working = false
        }
    }
}

/// What everyone will see, before they see it. Nothing leaves the log without this page.
struct SharePage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var item: FloorItem?
    @State private var missing = false
    @State private var working = false

    private var ref: FloorItem.Ref { .init(kind: .trade, id: id) }

    var body: some View {
        VStack(spacing: 0) {
            TopBar(left: "Share on the Floor") { Button("Cancel", action: cancel).buttonStyle(Reach(.trailing)) }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let item {
                        Words(
                            [
                                .app(
                                    item.shared
                                        ? "Everyone on the Floor sees this:" : "Everyone on the Floor will see this:"
                                )
                            ],
                            size: 24
                        )
                        FloorRow(item: item, opens: false, still: true).padding(.leading, -24).padding(.trailing, -20)
                        Words([.app("They won’t see which account it was, my check-in, or my other trades.")], size: 19)
                    } else if missing {
                        Words([.app("This trade"), .mine("isn’t in my account yet.")], size: 56)
                        Words([.app("It goes there when there’s a connection. Then I can share it.")], size: 25)
                    }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
            }
            FloorTray {
                if let item {
                    Main(label: item.shared ? "Stop sharing it" : "Share it") { share(!item.shared) }.disabled(working)
                        .padding(.bottom, 10)
                } else if missing {
                    Main(label: "Try again") { Task { await load() } }.padding(.bottom, 10)
                }
                Rule(faint: true)
            }
        }
        .modifier(Settles(by: 0))
        .task { await load() }
    }

    private func load() async {
        missing = false
        await pit.sync.now()
        await pit.floor.attempt { item = try await pit.floor.thread(ref)?.item }
        missing = item == nil
    }

    private func cancel() {
        pit.floor.path = []
        pit.show(.trades)
        pit.page = .trade(id)
    }

    private func share(_ on: Bool) {
        guard let service = pit.floor.service, !working else { return }
        working = true
        Task {
            if await pit.floor.attempt({ try await service.share(trade: id, on: on) }) {
                pit.floor.scope = .everyone
                if !on { pit.floor.drop(ref) }
                leave()
                // An older trade lands far down the feed, so it opens instead, the way the others see it.
                if on { pit.floor.open(.item(ref)) }
                await pit.floor.arrive()
            }
            working = false
        }
    }
}

/// Reporting. It leaves this trader's screen at once, and goes to the people who run the app.
struct ReportPage: View {
    let what: Reported
    @Environment(Pit.self) private var pit
    @Environment(\.leave) private var leave
    @State private var sent = false
    @State private var working = false

    var body: some View {
        Group {
            if sent {
                GeometryReader { screen in
                    VStack(spacing: 0) {
                        TopBar(left: "Report") { Button("Done", action: done).buttonStyle(Reach(.trailing)) }
                        SentenceView(phrases: phrases, largest: 60, ink: .ink).padding(.leading, 24).padding(
                            .trailing,
                            20
                        ).padding(.bottom, 14)
                        Tray(question: "After a block, neither of us sees what the other writes. They aren’t told.") {
                            Main(label: "Block \(what.name) too", action: block).disabled(working).padding(.top, 8)
                            Plain(label: "That’s enough", action: done)
                        }
                        .fitted(to: screen.size)
                    }
                }
            } else {
                Asking(left: "Report", cancel: leave, phrases: phrases, largest: 60) {
                    Tray(question: "They aren’t told who reported it.") {
                        ForEach(ReportReason.allCases, id: \.self) { reason in
                            Answer(label: reason.label, size: 34, height: 58) { send(reason) }
                        }
                    }
                    .disabled(working)
                }
            }
        }
        .modifier(Settles(by: 0))
    }

    private var phrases: [Phrase] {
        if sent {
            return [
                .app("Thanks. It went to the people who run"), .mine(Bundle.main.appName + "."),
                .app("They answer within a day."),
            ]
        }
        return what.kind == .person
            ? [.mine(what.name), .app("is"), .blank] : [.mine(what.name), .app("wrote something that’s"), .blank]
    }

    private func send(_ reason: ReportReason) {
        guard let service = pit.floor.service, !working else { return }
        working = true
        Task {
            if await pit.floor.attempt({ try await service.report(what, reason) }) {
                if what.kind == .trade || what.kind == .post {
                    pit.floor.drop(.init(kind: what.kind == .trade ? .trade : .post, id: what.id))
                }
                sent = true
            }
            working = false
        }
    }

    private func block() {
        guard let service = pit.floor.service, !working else { return }
        working = true
        Task {
            if await pit.floor.attempt({ try await service.block(what.by, on: true) }) {
                pit.floor.drop(person: what.by)
                pit.calls.shut(out: what.by)
                await pit.floor.loadChats()
                done()
                if !pit.floor.groups(with: what.by).isEmpty { pit.floor.open(.person(what.by)) }
            }
            working = false
        }
    }

    /// What was reported is gone for this trader, so its own page goes too.
    private func done() {
        pit.floor.path.removeAll { stop in
            if case .item(let ref) = stop.page { return ref.id == what.id }
            return false
        }
        leave()
    }
}
