import SwiftUI

/// Every small picture the app uses, named for what it means. Pages ask for a meaning and never for a file,
/// so a picture is changed here once. Words stay beside them, except for a reply and props, which show a count.
enum Symbol: CaseIterable {
    // The tabs.
    case today, journal, accounts, floor, chats
    // The top of a tab.
    case notices, find, filter
    // A post.
    case reply, props
    // People and calls.
    case call, hangUp, mute, speaker, camera
    // A trade and the plan.
    case share, pitBoss, plan, sleep, news, chart, fees
    // Settings.
    case habit, person, privacy, learn, idea, signOut

    /// The outline of this picture, which is how it normally looks.
    var outline: Picture {
        switch self {
        case .today: .apple("house")
        case .journal: .apple("book")
        case .accounts: .ours("wallet")
        case .floor: .apple("person.3")
        case .chats: .apple("bubble.left.and.bubble.right")
        case .notices: .apple("bell")
        case .find: .apple("magnifyingglass")
        case .filter: .apple("line.3.horizontal.decrease")
        case .reply: .apple("bubble.left")
        case .props: .apple("hand.thumbsup")
        case .call: .apple("phone")
        case .hangUp: .apple("phone.down.fill")
        case .mute: .apple("mic.slash")
        case .speaker: .apple("speaker.wave.2")
        case .camera: .apple("video")
        case .share: .apple("square.and.arrow.up")
        case .pitBoss: .ours("pit-boss")
        case .plan: .apple("list.clipboard")
        case .sleep: .apple("moon")
        case .news: .apple("clock")
        case .chart: .apple("chart.xyaxis.line")
        case .fees: .apple("dollarsign.circle")
        case .habit: .apple("dumbbell")
        case .person: .apple("person.crop.circle")
        case .privacy: .apple("checkmark.shield")
        case .learn: .apple("graduationcap")
        case .idea: .apple("lightbulb")
        case .signOut: .apple("rectangle.portrait.and.arrow.right")
        }
    }

    /// The solid form, for the open tab and for props I gave. The others have none and keep their outline.
    var filled: Picture {
        switch self {
        case .today: .apple("house.fill")
        case .journal: .apple("book.fill")
        case .accounts: .ours("wallet-on")
        case .floor: .apple("person.3.fill")
        case .chats: .apple("bubble.left.and.bubble.right.fill")
        case .props: .apple("hand.thumbsup.fill")
        default: outline
        }
    }

    /// Where a picture comes from. A wrong name draws nothing and says nothing, so SymbolTests loads every one.
    enum Picture: Hashable {
        /// One of Apple's own, by its system name.
        case apple(String)
        /// A drawing in Assets, for the few that Apple doesn't have.
        case ours(String)
    }
}

/// Draws a symbol in the color around it. VoiceOver skips it, because the words beside it say the same.
/// Where there are no words, put the spoken label on the button.
struct SymbolPicture: View {
    let symbol: Symbol
    /// The size of the letters it stands beside.
    var size: CGFloat = 20
    var isFilled = false
    /// Follows the text size setting. For rows and buttons, whose words grow too.
    var grows = false
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    var body: some View {
        let points = grows ? size * textScale : size
        picture(at: points).accessibilityHidden(true)
    }

    @ViewBuilder private func picture(at points: CGFloat) -> some View {
        switch isFilled ? symbol.filled : symbol.outline {
        case .apple(let name):
            Image(systemName: name).font(.system(size: points, weight: .medium))
        case .ours(let name):
            // Apple draws its symbols a little larger than their letters, and ours have to match them.
            Image(name).resizable().scaledToFit().frame(width: points * 1.25, height: points * 1.25)
        }
    }
}
