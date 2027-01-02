import SwiftUI

/// The chats as a page of their own.
struct ChatsPage: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let floor = pit.floor
        VStack(spacing: 0) {
            TitleBar(title: "Chats", note: floor.service?.isPretend == true ? "Made-up people" : nil) {
                NoticesBell()
                MyPageCorner()
            }
            Hair()
            ZStack(alignment: .bottom) {
                ChatList().frame(maxHeight: .infinity)
                FloorTray(room: 6) {
                    FoldingAction(label: "New chat", folded: false) { floor.open(.newChat) }
                    Color.panelLine.frame(height: 1)
                }
            }
        }
        .task { await floor.loadChats() }
    }
}
