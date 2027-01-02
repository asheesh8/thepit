import SwiftUI

// MARK: The feed

struct FeedPage: View {
    @Environment(Pit.self) private var pit
    @Namespace private var line
    /// Reading, further down: the words and the panel behind "Say something" go, so there is more room to read.
    @State private var folded = false

    var body: some View {
        let floor = pit.floor
        VStack(spacing: 0) {
            TitleBar(title: "Floor", note: floor.service?.isPretend == true ? "Made-up people" : nil) {
                Button {
                    floor.open(.people)
                } label: {
                    SymbolPicture(symbol: .find).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(Pressed()).accessibilityLabel("Find someone")
                NoticesBell()
                MyPageCorner()
            }
            scopes
            Hair()
            // The feed goes on behind the panel and never changes its own size, so no post moves when the panel does.
            ZStack(alignment: .bottom) {
                Feed(scope: floor.scope, folded: $folded).id(floor.scope)
                    .frame(maxHeight: .infinity)
                FloorTray(snug: folded, room: 6) {
                    FoldingAction(label: "Say something", folded: folded) { floor.open(.write) }
                    Color.panelLine.frame(height: 1).opacity(folded ? 0 : 1)
                }
            }
        }
        .onChange(of: floor.scope) { withAnimation(.settle) { folded = false } }
        .task(id: floor.scope) { await floor.load(floor.scope) }
    }

    private var scopes: some View {
        let floor = pit.floor
        return HStack(spacing: 22) {
            ForEach(Floor.Scope.allCases, id: \.self) { scope in
                let here = floor.scope == scope
                Button {
                    withAnimation(.settle) { floor.scope = scope }
                } label: {
                    Text(scope.rawValue).font(here ? .pitBold(21) : .custom(PitFont.regular, fixedSize: 21)).tracking(
                        -0.4
                    ).lineLimit(1).minimumScaleFactor(0.7)
                        .overlay(alignment: .bottom) {
                            if here {
                                Color.mark.frame(height: 3).offset(y: 3).matchedGeometryEffect(id: "line", in: line)
                            }
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .foregroundStyle(here ? Color.ink : Color.soft)
                .buttonStyle(Pressed())
                .accessibilityAddTraits(here ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24).padding(.bottom, 4)
    }
}

/// The shared bottom action, drawn so that it can fold: the words and the panel go, and the square stays exactly where
/// it is.
struct FoldingAction: View {
    let label: String
    let folded: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: action) {
                Text(label).font(.pitBold(27)).tracking(-0.6).lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            .opacity(folded ? 0 : 1).allowsHitTesting(!folded)
            .animation(.easeOut(duration: folded ? 0.12 : 0.25), value: folded)
            // The square says the same, and it is always there.
            .accessibilityHidden(true)
            Button(action: action) {
                Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.buttonInk)
                    .frame(width: 36, height: 36).background(Color.button)
                    // Keeps it apart from a dark picture or a filled button that scrolls under it.
                    .padding(3).background(Color.ground.opacity(folded ? 1 : 0)).padding(-3)
                    .frame(width: 56, height: 56, alignment: .trailing).contentShape(Rectangle())
            }
            .buttonStyle(Pressed()).accessibilityLabel(label).accessibilityIdentifier(folded ? "folded" : "unfolded")
        }
    }
}

private struct Feed: View {
    let scope: Floor.Scope
    @Binding var folded: Bool
    @Environment(Pit.self) private var pit
    /// Where the feed was when it last turned around. Kept aside, so scrolling doesn't draw the feed again.
    private final class Place { var turned: CGFloat = 0, last: CGFloat = 0 }
    @State private var place = Place()

    /// Folds after a real scroll down, unfolds after one back up. A finger that only wavers changes nothing.
    private func scrolled(to y: CGFloat) {
        // Pulled past the top, or back at it.
        if y < 24 {
            place.turned = y
            place.last = y
            if folded { withAnimation(.settle) { folded = false } }
            return
        }
        if (y > place.last) != (place.last > place.turned), y != place.last { place.turned = place.last }
        place.last = y
        let way = y - place.turned
        if way > 40, !folded { withAnimation(.settle) { folded = true } }
        if way < -60, folded { withAnimation(.settle) { folded = false } }
    }

    var body: some View {
        let floor = pit.floor
        let refs = floor.lists[scope]
        ScrollView {
            if let refs, refs.isEmpty {
                if scope == .following {
                    NobodyYet()
                } else {
                    Words([.app("It’s quiet."), .mine("Go first.")], size: 40).padding(.leading, 24).padding(
                        .trailing,
                        20
                    ).padding(.top, 10)
                }
            }
            LazyVStack(spacing: 12) {
                ForEach(refs ?? [], id: \.self) { ref in
                    if let item = floor.items[ref] {
                        FloorRow(item: item)
                            .onAppear { if ref == refs?.last { Task { await floor.load(scope, more: true) } } }
                    }
                }
            }
            .padding(.top, 12)
            .onGeometryChange(for: CGFloat.self) {
                -$0.frame(in: .named("feed")).minY
            } action: {
                scrolled(to: $0)
            }
        }
        .coordinateSpace(.named("feed"))
        .contentMargins(.bottom, 130, for: .scrollContent)
        .background(Color.ground)
        .refreshable { await floor.load(scope) }
        .transition(.opacity)
    }
}

/// Following, before there is anything in it: a few people to start with, right here.
private struct NobodyYet: View {
    @Environment(Pit.self) private var pit
    @State private var people: [FloorPerson]?
    /// This trader follows people already, and they haven't said anything.
    @State private var some = false

    var body: some View {
        let floor = pit.floor
        VStack(alignment: .leading, spacing: 0) {
            if let people {
                VStack(alignment: .leading, spacing: 14) {
                    Words(
                        some
                            ? [.app("Nobody I follow has"), .mine("said anything"), .app("yet.")]
                            : [.app("I don’t follow"), .mine("anyone"), .app("yet.")],
                        size: 40
                    )
                    if people.contains(where: \.following) {
                        FillButton(label: "See what they’ve said", on: false) { Task { await look() } }.transition(
                            .opacity
                        )
                    }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.top, 10).padding(.bottom, 20)
                PeopleBlock(people: people) { person in
                    FillButton(
                        label: person.following ? "Following" : "Follow",
                        on: person.following,
                        paper: .card,
                        size: 16
                    ) { withAnimation(.settle) { floor.follow(person, in: $people) } }
                }
            }
        }
        .task {
            guard people == nil, let service = floor.service else { return }
            await floor.attempt {
                let all = try await service.people("", .all)
                some = all.contains(where: \.following)
                withAnimation(.settle) { people = Array(all.filter { !$0.following }.prefix(6)) }
            }
        }
    }

    /// With something to read, the feed takes this page's place. Without, it says so, and the others are still here to
    /// follow.
    private func look() async {
        await pit.floor.load(.following)
        guard pit.floor.lists[.following]?.isEmpty == true else { return }
        withAnimation(.settle) {
            some = true
            people?.removeAll(where: \.following)
        }
    }
}
