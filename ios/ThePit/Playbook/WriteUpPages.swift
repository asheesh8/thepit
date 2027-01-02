import SwiftUI

// MARK: Write-ups

/// What a run of tests showed: one thing seen, one thing learned, one thing to carry on with.
struct WriteUpPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    @State private var step = 0
    @State private var texts = ["", "", ""]

    private let starts = ["I saw", "It taught me", "Next time I’ll"]
    private let questions = [
        "What kept showing up?", "What do I know now that I didn’t?", "One thing to carry into the next run.",
    ]
    private let ideas = [
        ["it works best after a sweep", "most losers came late in the session", "I’d have skipped half of these"],
        ["wait for the close", "the first try is the good one", "it needs room to the next level"],
        ["only take it in the first hour", "test 20 more before I trade it", "write down the ones I skip"],
    ]

    private var typed: String { texts[step].trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let count = pit.playbook.fresh(id).count
        let before = (0..<step).flatMap { i -> [Phrase] in
            texts[i].isEmpty ? [] : [.app(starts[i]), .mine(texts[i].ended)]
        }
        Asking(
            left: pit.playbook.strategy(id)?.name ?? "",
            back: step == 0
                ? nil
                : {
                    pit.motion.move()
                    step -= 1
                },
            cancel: { pit.open(.record(id)) },
            phrases: [.app("In"), .mine(count.of("test"))] + before + [.app(starts[step]), .blank],
            largest: step == 0 ? 76 : 46
        ) {
            Tray(question: questions[step]) {
                Typing(label: "In my words", text: $texts[step], ideas: ideas[step]).id(step)
                HStack(spacing: 20) {
                    Main(label: step == 2 ? "That’s it" : "Next", carries: false) {
                        texts[step] = typed
                        next(count)
                    }.disabled(typed.isEmpty)
                    if step > 0 {
                        Plain(label: "Skip") {
                            texts[step] = ""
                            next(count)
                        }
                    }
                }
                .padding(.vertical, 12)
            }
        }
        .sensoryFeedback(.selection, trigger: step)
    }

    private func next(_ count: Int) {
        if step < 2 {
            pit.motion.move()
            step += 1
            return
        }
        pit.playbook.put(
            WriteUp(
                strategy: id,
                title: "\(count.of("test")), \(pit.day.short)",
                body: texts[0],
                tests: count,
                lesson: texts[1],
                next: texts[2]
            )
        )
        pit.open(.taught(id))
    }
}

/// What a strategy's tests showed, newest first.
struct TaughtPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit
    var body: some View {
        Screen {
            BackBar(to: "Trades and tests", back: { pit.open(.record(id)) }) {}
            PlaybookTitle(name: "What the tests taught me")
        } content: {
            PlaybookGround { ForEach(pit.playbook.writeUps(of: id)) { WriteUpRow(writeUp: $0) } }
        } panel: {
            HStack { PanelButton(label: "Test it") { pit.open(.testing(id)) } }.padding(.bottom, 4)
        }
    }
}

/// One write-up. What they said they'd do next can be ticked off.
struct WriteUpRow: View {
    let writeUp: WriteUp
    @Environment(Pit.self) private var pit
    @State private var removing = false
    @State private var sharing = false

    var body: some View {
        Block {
            HStack {
                Text(writeUp.title + (writeUp.shared ? ", shared" : "")).font(.pitLabel(15)).foregroundStyle(Color.soft)
                    .lineLimit(2)
                Spacer()
                MoreMenu {
                    if pit.sync.isOn || writeUp.shared {
                        Button(writeUp.shared ? "Stop sharing" : "Share") {
                            if writeUp.shared { share(false) } else { sharing = true }
                        }
                    }
                    Button("Remove", role: .destructive) { removing = true }
                }
            }
            .padding(.horizontal, 14)
            Hair()
            BlockRow(name: "I saw", value: writeUp.body, style: .over)
            if !writeUp.lesson.isEmpty {
                Hair()
                BlockRow(name: "It taught me", value: writeUp.lesson, style: .over)
            }
            if !writeUp.next.isEmpty {
                Hair()
                Button {
                    pit.playbook.mark(writeUp.id, done: !writeUp.done)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(writeUp.done ? "I did it" : "Next time I’ll").font(.pitLabel(13)).foregroundStyle(
                                Color.soft
                            )
                            Text(writeUp.next).font(.pitButton(19)).tracking(-0.2)
                        }
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(
                            writeUp.done ? Color.onInk : .clear
                        )
                        .frame(width: 28, height: 28).background(writeUp.done ? Color.on : .clear)
                        .overlay { Rectangle().strokeBorder(Color.ink, lineWidth: 1.5) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(Pressed())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Next time I’ll \(writeUp.next)")
                .accessibilityValue(writeUp.done ? "done" : "not done yet")
                .accessibilityAddTraits(writeUp.done ? [.isButton, .isSelected] : .isButton)
            }
        }
        .confirmationDialog("Remove this write-up?", isPresented: $removing, titleVisibility: .visible) {
            Button("Remove it", role: .destructive) { pit.playbook.remove(writeUp: writeUp.id) }
        } message: {
            Text("The tests stay.")
        }
        .confirmationDialog("Share this write-up?", isPresented: $sharing, titleVisibility: .visible) {
            Button("Share it") { share(true) }
        } message: {
            Text("Anyone on \(Bundle.main.appName) can read it. The tests themselves stay private.")
        }
    }

    private func share(_ isShared: Bool) { pit.playbook.share(writeUp.id, isShared) }
}
