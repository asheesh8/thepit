import SwiftUI

/// Today while I can still trade: what I can lose, and the three ways a trade can end. The plan is one tap away.
struct OpenDayView: View {
    let state: DayState
    @Environment(Pit.self) private var pit
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Screen {
            TabTitle(title: pit.day.name) {}
        } content: {
            GeometryReader { area in
                // Big news comes close while the page is open, so it looks at the clock now and then.
                TimelineView(.periodic(from: .now, by: 20)) { _ in
                    let sentence = aside(news: Market(day: pit.day, now: Clock.now).urgent)
                    ScrollView {
                        page(isShort: area.size.height < 430, aside: sentence)
                            .padding(.horizontal, 24)
                            .frame(minHeight: area.size.height, alignment: .top)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
                }
            }
        } panel: {
            // The shorter question stays on one line at the largest text sizes.
            Text(textSize.isAccessibilitySize ? "How did it go?" : "Just traded? How did it go?")
                .font(.pitLabel(16))
                .padding(.bottom, 10)
                .modifier(Arrives())
            resultButtons
        }
    }

    /// A short page, as on an iPhone SE, has room for the ruler or one more line, not both.
    /// With the largest text the page scrolls, so my own note goes last: what has to be seen stays in sight.
    private func page(isShort: Bool, aside: Aside?) -> some View {
        let noteGoesLast = textSize.isAccessibilitySize && aside?.isNote == true
        // The small picture of a call stands under the number, so the page makes room for it there.
        let hasCallPicture = pit.calls.pictureOverApp != nil
        let isFull = aside != nil || hasClosed
        return VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 8).frame(maxHeight: hasCallPicture ? 8 : 84)
            // A smaller number leaves room for the whole plan. It is still the biggest thing on the page.
            Tally(value: state.left, largest: isShort && textSize.isAccessibilitySize ? 108 : 158, motion: pit.motion)
            Words(meaning, size: 25).padding(.top, 20)
            let hasRoomForRuler = !isShort || !isFull
            if let stop = pit.checkIn.stop, hasMoved, hasRoomForRuler, !textSize.isAccessibilitySize, !hasCallPicture {
                LimitRuler(stop: stop.loss, left: state.left).padding(.top, 22)
            }
            Spacer(minLength: 20).leavesRoomForCallPicture()
            if let aside, !noteGoesLast { asideWords(aside) }
            if hasClosed {
                Hair()
                BottomLine(words: "Close the day") { pit.page = .close(pit.day) }
            }
            Hair()
            BottomLine(symbol: .plan, name: "My plan", words: pit.checkIn.waitingFor ?? "") { pit.page = .plan }
            if let aside, noteGoesLast { asideWords(aside).padding(.top, 8) }
        }
    }

    /// Until something is lost or made, a ruler would only repeat the number.
    private var hasMoved: Bool { state.count > 0 || state.unlogged != 0 }

    /// New York is done, so the day can be closed from here. What I signed stays one tap away all the same.
    private var hasClosed: Bool { pit.day.newYorkHasClosed() }

    private var meaning: [Phrase] {
        let trades = Phrase.mine(state.tradesLeft.of("more trade") + ".")
        let account = state.account?.name ?? "the account"
        switch state.nearest {
        case .stop: return [.app("left to lose today, in"), trades]
        case .account: return [.app("left before \(account) fails, in"), trades]
        case .daily: return [.app("left of \(account)’s daily limit, in"), trades]
        }
    }

    // MARK: One line about the number

    private struct Aside {
        var name: String?
        let value: String
        var isNote = false
        var open: (() -> Void)?
    }

    /// At most one: why the number may be wrong, then big news that is close, then what I told myself, until my
    /// first trade or until New York closes.
    private func aside(news: String?) -> Aside? {
        if let account = state.account, account.rule == .unknown {
            return Aside(name: "I can’t warn you before \(account.name) fails", value: "Tell me how its limit moves") {
                pit.page = .rules(account.id)
            }
        }
        if let missing = state.missing { return Aside(name: "Why it’s lower than my log", value: missing) }
        if let news { return Aside(value: news) { pit.page = .market } }
        guard state.count == 0, !hasClosed, let last = pit.ledger.noteForToday(pit.day) else { return nil }
        let when = last.day == pit.day.previous ? "Last session" : "On \(last.day.short)"
        return Aside(name: "\(when) I told myself", value: last.note, isNote: true)
    }

    @ViewBuilder private func asideWords(_ aside: Aside) -> some View {
        let words = VStack(alignment: .leading, spacing: 1) {
            if let name = aside.name { Text(name).foregroundStyle(Color.soft) }
            Text(aside.value).underline(aside.open != nil)
        }
        .font(.custom(PitFont.regular, size: 19, relativeTo: .body))
        .multilineTextAlignment(.leading)
        .padding(.bottom, 18)
        if let open = aside.open {
            Button(action: open) { words.frame(minHeight: 44, alignment: .topLeading).contentShape(Rectangle()) }
                .buttonStyle(Pressed())
                .accessibilityIdentifier(aside.name == nil ? "market" : "aside")
        } else {
            words.accessibilityElement(children: .combine)
        }
    }

    // MARK: Panel

    /// All three the same size. A loss isn't the day's main event.
    private var resultButtons: some View {
        HStack(spacing: 0) {
            resultButton("Lost", .lost)
            Color.line.frame(width: 1)
            resultButton("Made", .made)
            Color.line.frame(width: 1)
            resultButton("Even", .even)
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(Color.card)
        .overlay { Rectangle().strokeBorder(Color.line, lineWidth: 1).allowsHitTesting(false) }
        .modifier(Arrives())
        .padding(.bottom, 4)
    }

    private func resultButton(_ label: String, _ kind: LogView.Kind) -> some View {
        Flying(text: label, behind: .card) {
            pit.page = .log(kind)
        } words: { lifts in
            Text(label).font(.pitBold(24)).tracking(-0.6).lineLimit(1).fixedSize()
                .modifier(lifts)
                .frame(maxWidth: .infinity, minHeight: 62)
                .contentShape(Rectangle())
        }
    }
}
