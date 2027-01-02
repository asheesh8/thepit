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
struct ChatName: View {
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
        let floor = pit.floor
        let new = floor.isNew(chat)
        let key = AnyHashable(chat.id)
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
        let said = CallWords.short(last.body)
        let mine = last.by == pit.floor.me?.id
        if CallWords.isCall(last.body) { return "\(mine ? "I" : last.name) \(said)" }
        return mine ? "Me: \(said)" : chat.group ? "\(last.name): \(said)" : said
    }
}
