import SwiftUI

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
