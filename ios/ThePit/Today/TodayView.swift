import SwiftUI

struct TodayView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let state = pit.state
        switch state.page {
        case .hold(let hold): HoldView(hold: hold)
        case .stopped(let why): StoppedView(why: why, state: state)
        case .open: OpenDayView(state: state)
        case .notCheckedIn(let started): morning(started)
        case .notTrading: resting
        case .closed: closed
        }
    }

    @ViewBuilder private var signed: some View {
        if let at = pit.checkIn.signedAt {
            Button("Signed \(at.formatted(date: .omitted, time: .shortened))") { pit.page = .checkIn }.buttonStyle(Reach(.trailing))
        }
    }

    // MARK: Not trading

    private func morning(_ started: Bool) -> some View {
        Screen {
            TabTitle(title: "Today", note: pit.day.shortName) {}
        } content: {
            page {
                Words(started ? [.app("I haven’t"), .mine("finished"), .app("checking in.")] : [.app("I haven’t"), .mine("checked in"), .app("yet.")], size: 80)
                if let last = pit.ledger.noteForToday(pit.day) {
                    Words([.app(last.day == pit.day.previous ? "Last session I wrote:" : "On \(last.day.short) I wrote:"), .mine(last.note.ended)], size: 28)
                }
                if let change = pit.ledger.book.weeks.last?.change, !change.isEmpty {
                    Words([.app("This week I’m changing one thing:"), .mine(change.ended)], size: 28)
                }
            }
        } panel: {
            Shout(label: started ? "Finish checking in" : "Check in", size: started ? 40 : 56, action: pit.openCheckIn)
            if let day = pit.unclosed {
                Plain(label: "Close \(day == pit.day ? "today" : day.name)") { pit.page = .close(day) }
            }
            Rule(faint: true)
        }
    }

    private var resting: some View {
        Screen {
            TabTitle(title: "Today", note: pit.day.shortName) { signed }
        } content: {
            page {
                Words([.app("I’m"), .mine("not trading"), .app("today.")], size: 80)
                Words([.app("Sitting out counts as a day I kept my limits.")], size: 28)
            }
        } panel: {
            Shout(label: "Close the day", size: 44) { pit.page = .close(pit.day) }
            Plain(label: "I took a trade anyway") { pit.page = .log(nil) }
            Rule(faint: true)
        }
    }

    private var closed: some View {
        let closing = pit.ledger.closing(pit.day), trades = pit.ledger.trades(on: pit.day)
        var words: [Phrase] = [.app("I didn’t trade, and I"), .mine("kept my limits.")]
        if let closing, closing.traded { words = [.app(trades.isEmpty ? "I traded and" : "I traded \(trades.count.times) and")] + closing.result + trades.outsidePlan }
        return Screen {
            TabTitle(title: "Today", note: pit.day.shortName) { signed }
        } content: {
            page {
                Words([.mine(pit.day.name), .app("is closed.")], size: 80)
                Words(words, size: 30)
                if let note = closing?.note, !note.isEmpty { Words([.app("Next session:"), .mine(note.ended)], size: 30) }
            }
        } panel: {
            Plain(label: "See the week") { pit.show(.days) }
            Rule(faint: true)
        }
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let words = content()
        return GeometryReader { area in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) { words }
                    .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 20)
                    .frame(minHeight: area.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
    }
}

extension DayState {
    /// Why the number is lower than the log explains.
    var missing: String? {
        unlogged < 0 ? "A balance I typed fell \(abs(unlogged).dollars) more than my log shows, so I count that too." : nil
    }
}

extension CheckIn {
    var plan: [Phrase] {
        guard let waitingFor else { return [.app("I planned"), .mine("no trade today.")] }
        if setup == .own { return [.app("I’m waiting for"), .mine(waitingFor.ended)] }
        return [.app("I’m waiting for"), .mine(waitingFor + ","), .app("then a"), .mine("\(entryMinutes)-minute entry.")]
    }
}

/// A page that stops the day. Calm, with the one thing to read in red and little to tap.
struct StopPage<Content: View, Panel: View>: View {
    @ViewBuilder var content: Content
    @ViewBuilder var panel: Panel
    @Environment(Pit.self) private var pit

    var body: some View {
        Screen {
            TabTitle(title: "Today", note: pit.day.shortName) {
                if let at = pit.checkIn.signedAt { Text("Signed \(at.formatted(date: .omitted, time: .shortened))") }
            }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) { content }.padding(.leading, 24).padding(.trailing, 20)
            }
            .scrollBounceBehavior(.basedOnSize)
        } panel: { panel }
    }
}

/// The promise, being kept.
struct HoldView: View {
    let hold: Hold
    @Environment(Pit.self) private var pit

    var body: some View {
        if hold.promise == .oneMicro {
            StopPage {
                Words([.mine("One micro.")], size: 92).foregroundStyle(Color.mark).padding(.top, 6)
                Words(why, size: 36)
            } panel: {
                Main(label: "I’ve dropped to one micro") { pit.motion.cross(); pit.ledger.change { $0.hold = nil } }
                done
            }
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let left = max(0, Int(hold.until.timeIntervalSince(Clock.now).rounded(.up)))
                StopPage {
                    if left > 0 {
                        Huge(text: String(format: "%d:%02d", left / 60, left % 60), largest: 160).foregroundStyle(Color.mark).padding(.top, 10)
                            .accessibilityLabel("\(left / 60) minutes \(left % 60) seconds left")
                        Words(why, size: 36)
                    } else {
                        Words([.mine("That’s 15 minutes.")], size: 80).padding(.top, 6)
                        Words(pit.checkIn.signedAt == nil ? [.app("If I trade again, I check in first.")] : pit.checkIn.plan, size: 32)
                    }
                } panel: {
                    if left > 0 {
                        Text("The market will still be here.").font(.pitLabel(20)).padding(.bottom, 14)
                        Rule(faint: true)
                    } else {
                        // Both are fine choices, so neither is bigger.
                        Main(label: "Back to my plan") { pit.motion.cross(); pit.ledger.change { $0.hold = nil } }
                        Main(label: "I’m done for today", action: stop).padding(.vertical, 10)
                    }
                    if left > 0 { done }
                }
            }
        }
    }

    private var done: some View {
        Plain(label: "I’m done for today", action: stop)
    }

    private func stop() { pit.motion.cross(); pit.ledger.change { $0.hold = nil; $0.doneDay = pit.day; $0.doneCount = pit.ledger.trades(on: pit.day).count } }

    private var why: [Phrase] {
        switch (hold.signed, hold.reason) {
        case (true, .twoLosses): [.app("I signed this: if I lose two in a row, I"), .mine(hold.promise.words + ".")]
        case (true, .moneyBack): [.app("I want"), .mine("my money back."), .app("That’s when I"), .mine(hold.promise.words + ".")]
        case (false, .twoLosses): [.app("That’s two losses in a row, and I never checked in. I"), .mine("walk away for 15 minutes.")]
        case (false, .moneyBack): [.app("I want"), .mine("my money back,"), .app("and I never checked in. I"), .mine("walk away for 15 minutes.")]
        }
    }
}

/// A limit was reached, or I chose to stop. Stopping went right, so it is said in ink. Only going past it is red.
struct StoppedView: View {
    let why: DayState.Why
    let state: DayState
    @Environment(Pit.self) private var pit

    var body: some View {
        if why.isRed {
            StopPage { content } panel: { panel }
        } else {
            Screen {
                TabTitle(title: "Today", note: pit.day.shortName) {}
            } content: {
                ScrollView { VStack(alignment: .leading, spacing: 22) { content }.padding(.leading, 24).padding(.trailing, 20) }.scrollBounceBehavior(.basedOnSize)
            } panel: { panel }
        }
    }

    private var panel: some View { Main(label: "Close the day") { pit.page = .close(pit.day) }.padding(.bottom, 6) }

    @ViewBuilder private var content: some View {
        Words([.mine(why == .account ? "\(state.account?.name ?? "The account") has nothing left." : "I’m done for today.")], size: why == .account ? 64 : 88).foregroundStyle(why == .account ? Color.mark : .ink).padding(.top, 6)
        Words(reason, size: 32)
    }

    private var reason: [Phrase] {
        let stop = pit.checkIn.stop?.label ?? "", missing: [Phrase] = state.missing.map { [.app($0)] } ?? []
        let result: [Phrase] = state.net < 0
            ? [.app("I’ve lost"), .mine(abs(state.net).dollars), .app("in"), .mine(state.count.of("trade") + ".")]
            : [.app("I’ve taken"), .mine(state.count.of("trade") + ".")]
        switch why {
        case .loss where state.nearest == .daily:
            return [.app("\(state.account?.name ?? "The account") reached"), .mine("the firm’s daily limit."), .app("It opens again next session.")] + result + missing
        case .loss where state.net > state.low:
            return [.app("I said I’d stop at"), .mine(stop + "."), .app("I was down"), .mine(abs(state.low).dollars + ","), .app("and winning some back doesn’t reopen the day.")]
        case .loss, .trades: return [.app("I said I’d stop at"), .mine(stop + ".")] + result + missing
        case .reopened: return [.app("I closed the day, then"), .past("traded again.")] + result
        case .noTrade: return [.app("I said I"), .mine("wouldn’t trade today.")] + result
        case .account: return [.app("If the firm shows something else, fix the balance in Accounts.")]
        case .chose: return [.app("I chose to stop.")] + result
        case .again: return [.app("I chose to stop, then"), .past("traded again.")] + result
        case .promised: return [.app("I signed this: if I lose two in a row, I"), .mine("stop for the day.")] + result
        }
    }
}

private extension [Trade] {
    /// "1 trade wasn’t in my plan."
    var outsidePlan: [Phrase] {
        let off = filter { !$0.inPlan }.count
        guard off > 0 else { return [] }
        return [.mine(off.of("trade")), .app(off == 1 ? "wasn’t in my plan." : "weren’t in my plan.")]
    }
}
