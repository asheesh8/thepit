import SwiftUI

/// The week in limits kept. Profit isn't on this page.
struct ReviewView: View {
    @Environment(Pit.self) private var pit

    private var week: [TradingDay] { pit.earlier?.week ?? latest }

    /// This week, or last week while this one is still empty.
    private var latest: [TradingDay] {
        let this = pit.day.week, last = this[0].previous.week
        func any(_ week: [TradingDay]) -> Bool { week.contains { pit.ledger.closing($0) != nil || pit.checkIn(on: $0) != nil } }
        return !any(this) && any(last) ? last : this
    }

    /// A finished week with no note yet.
    private var unfinished: TradingDay? {
        let this = pit.day.week, last = this[0].previous.week
        let done = pit.ledger.closing(this[4]) != nil ? this : last
        guard done.contains(where: { pit.ledger.closing($0) != nil }), !pit.ledger.book.weeks.contains(where: { $0.week == done[0] }) else { return nil }
        return done[0]
    }

    var body: some View {
        let closings = week.compactMap { pit.ledger.closing($0) }
        let kept = closings.filter(\.keptLimits).count
        let streak = Pattern.streak(pit.store.signed, pit.ledger.book.closings, today: pit.day)
        Screen {
            JournalTitle(note: "\(week[0].short) to \(week[4].short)")
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Words(closings.isEmpty ? [.app("I haven’t"), .mine("closed a day"), .app(pit.earlier == nil ? "this week." : "that week.")]
                          : [.app("I kept my limits on"), .mine("\(kept) of \(closings.count.of("day")).")], size: 62)
                    VStack(spacing: 0) {
                        ForEach(week, id: \.self) { day in row(day) }
                        Rule()
                        weeks
                    }
                    if let habit { Words(habit, size: 27) }
                    if streak > 1 { Words([.app("I’ve opened and closed"), .mine("\(streak) days in a row.")], size: 27) }
                    ForEach(mistakes, id: \.self) { found in
                        Words([.app("When I \(found.tag.label), I lost"), .mine("\(found.lost) of \(found.all)."),
                               .app("On my other trades,"), .mine("\(found.otherLost) of \(found.otherAll).")], size: 27)
                    }
                    patterns
                    if let unfinished {
                        Button { pit.page = .week(unfinished) } label: {
                            Text("Finish the week").font(.pitButton(21)).foregroundStyle(Color.onInk)
                                .frame(maxWidth: .infinity, minHeight: 58).background(Color.on)
                        }
                        .buttonStyle(Pressed())
                    }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {
            if let day = pit.unclosed {
                Shout(label: "Close \(day.name)", size: 44) { pit.page = .close(day) }
                Rule(faint: true)
            } else if pit.ledger.book.closings.isEmpty {
                Plain(label: "Learn to journal") { pit.page = .learn }
                Rule(faint: true)
            }
        }
    }

    private func row(_ day: TradingDay) -> some View {
        let closing = pit.ledger.closing(day)
        let text: String = if let closing { closing.traded ? closing.outcome?.label ?? "" : "didn’t need a trade" }
            else if day > pit.day { "" }
            else if day == pit.day { "still open" }
            else { pit.checkIn(on: day) == nil ? "nothing written" : "never closed it" }
        let broke = closing.map { !$0.keptLimits } ?? false
        let stop: CheckIn.Stop? = broke ? pit.checkIn(on: day)?.stop : nil
        let said: String? = stop.map { "That morning I said I’d stop at \($0.label)." }
        let written = closing != nil || pit.checkIn(on: day) != nil
        return Button { pit.page = .day(day) } label: { VStack(alignment: .leading, spacing: 0) {
            Rule()
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(day.shortName).font(.pitLabel(18)).frame(minWidth: 46, alignment: .leading)
                Text(text)
                    .font(closing != nil ? .pitBold(31) : .custom(PitFont.regular, fixedSize: 31))
                    .tracking(-1).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(broke ? Color.mark : .ink)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 45)
            if let said {
                Text(said).font(.pitLabel(17)).multilineTextAlignment(.leading).padding(.bottom, 12)
            }
        }
        // The day a limit broke is the one to look at, so it carries the red mark.
        .padding(.leading, 24).padding(.trailing, 20)
        .foregroundStyle(Color.ink)
        .modifier(Marked(on: broke))
        .padding(.leading, -24).padding(.trailing, -20)
        .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .disabled(!written)
        .accessibilityLabel("\(day.name), \(text.isEmpty ? "not yet" : text)")
        .accessibilityHint(said ?? "")
    }

    /// Earlier weeks, one at a time.
    private var weeks: some View {
        let before = pit.ledger.book.closings.contains { $0.day < week[0] }
        return HStack {
            if before { Plain(label: "Week before") { pit.earlier = week[0].previous.week[0] } }
            Spacer()
            if pit.earlier != nil { Plain(label: "Back to now") { pit.earlier = nil } }
        }
    }

    /// What they said about the habit they chose, counted and not scored.
    private var habit: [Phrase]? {
        let answers = week.compactMap { pit.checkIn(on: $0) }.filter { $0.habitAnswer != nil }
        guard let habit = answers.last?.habit else { return nil }
        let went = answers.filter { $0.habitAnswer == .done }.count, later = answers.filter { $0.habitAnswer == .later }.count
        guard went + later > 0 else { return nil }
        if went == 0 { return [.app("I planned \(habit.name.lowercased()) for after trading on"), .mine(later.of("day") + ".")] }
        return [.app("I got \(habit.name.lowercased()) in before trading on"), .mine(went.of("day") + (later > 0 ? "," : "."))]
            + (later > 0 ? [.app("and planned it for after on"), .mine("\(later).")] : [])
    }

    private var mistakes: [Pattern.Mistake] { Pattern.mistakes(pit.ledger.book.trades) }

    @ViewBuilder private var patterns: some View {
        let days = Pattern.days(pit.store.signed, pit.ledger.book.closings).count
        let found = Pattern.find(pit.store.signed, pit.ledger.book.closings)
        // Straight after the week's own last line, a second line would only double it.
        let follows = habit != nil || !mistakes.isEmpty || Pattern.streak(pit.store.signed, pit.ledger.book.closings, today: pit.day) > 1
            || pit.earlier != nil || pit.ledger.book.closings.contains { $0.day < week[0] }
        VStack(alignment: .leading, spacing: 16) {
            if follows { Rule() }
            Text("What my check-ins say").font(.pitLabel(16)).accessibilityAddTraits(.isHeader)
            if days < Pattern.checkInsNeeded {
                Words([.app("Not enough yet. I start comparing after"), .mine("\(Pattern.checkInsNeeded) closed days."), .app("I have"), .mine("\(days).")], size: 27)
            } else if found.isEmpty, let missing = Pattern.missing(pit.store.signed, pit.ledger.book.closings) {
                Words([.app("Nothing stands out yet."), .mine(missing)], size: 27)
            } else if found.isEmpty {
                Words([.app("Nothing stands out. Sleep, mood and arguments haven’t lined up with broken limits.")], size: 27)
            } else {
                ForEach(found.prefix(3)) { pattern in
                    VStack(alignment: .leading, spacing: 6) {
                        Words([.app("\(pattern.when) I broke my limits on"), .mine("\(pattern.broke) of \(pattern.days.of("day")).")], size: pattern == found.first ? 44 : 29)
                        Words([.app(pattern.otherwise), .mine("\(pattern.otherBroke) of \(pattern.otherDays).")], size: pattern == found.first ? 44 : 29)
                    }
                }
                if let late = Pattern.late(pit.ledger.book.trades) {
                    Words([.app("After 10:30 in New York I went off plan on"), .mine("\(late.off) of \(late.all.of("trade"))."),
                           .app("Before that,"), .mine("\(late.earlyOff) of \(late.earlyAll).")], size: 29)
                }
                Text("From \(days) closed days. They’re worked out on this iPhone.").font(.pitLabel(15))
            }
        }
    }
}

/// Once a week: the limit broken most, and one thing to change.
struct WeekView: View {
    private enum Step { case broke, change }
    let week: TradingDay
    @Environment(Pit.self) private var pit
    @Environment(Motion.self) private var motion: Motion?
    @State private var step = Step.broke
    @State private var broke: Closing.Kept?
    @State private var change = ""

    private var closings: [Closing] { week.week.compactMap { pit.ledger.closing($0) } }

    /// Most broken first.
    private var options: [(kept: Closing.Kept, days: Int)] {
        Closing.Kept.allCases.filter { $0 != .kept }.map { kept in (kept, closings.filter { $0.traded && $0.outcome == kept }.count) }.sorted { $0.1 > $1.1 }
    }

    var body: some View {
        switch step {
        case .broke:
            Asking(left: "Week of \(week.short)", cancel: { pit.page = .tabs }, phrases: [.app("This week I mostly"), .blank], largest: 76) {
                Tray(question: "What did you do most?") {
                    if closings.allSatisfy(\.keptLimits) { Answer(label: "kept my limits", size: 34, height: 58) { motion?.move(); broke = .kept; step = .change } }
                    ForEach(options, id: \.kept) { option in
                        Answer(label: option.kept.label + (option.days > 0 ? ", \(option.days.of("day"))" : ""), size: 32, height: 56) { motion?.move(); broke = option.kept; step = .change }
                    }
                }
            }
        case .change:
            Asking(left: "", back: { motion?.move(); step = .broke }, cancel: { pit.page = .tabs },
                   phrases: [.app("This week I mostly"), .mine((broke?.label ?? "") + ".")] + money + [.app("Next week I change one thing:"), change.isEmpty ? .blank : .mine(change)], largest: 48) {
                Tray(question: "One thing, small enough to do every day.") {
                    Line(label: "The one change", text: $change, done: save)
                    Main(label: "Keep it", carries: false, action: save).disabled(change.trimmingCharacters(in: .whitespaces).isEmpty).padding(.vertical, 12)
                }
            }
        }
    }

    /// Fees against payouts this month, if any were written down.
    private var money: [Phrase] {
        let items = pit.ledger.book.money.filter { $0.day.year == pit.day.year && $0.day.month == pit.day.month }
        let fees = items.filter { $0.kind == .fee }.reduce(0) { $0 + $1.amount }, paid = items.filter { $0.kind == .payout }.reduce(0) { $0 + $1.amount }
        return fees == 0 ? [] : [.app("This month I paid"), .mine(fees.dollars), .app("in fees and was paid"), .mine(paid.dollars + ".")]
    }

    private func save() {
        let text = change.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        pit.ledger.change { book in
            book.weeks.removeAll { $0.week == week }
            book.weeks.append(WeekNote(week: week, broke: broke == .kept ? nil : broke, change: text))
        }
        pit.show(.days)
    }
}

/// Where the answers live, and how to take them or delete them.
struct AboutView: View {
    @Environment(Pit.self) private var pit
    @State private var erasing = false
    @State private var working = false
    @State private var failed = false

    private struct Copy: Encodable {
        var checkIns: [CheckIn]
        var book: Ledger.Book
        var strategies: [Strategy]
        var tests: [TestTrade]
        var writeUps: [WriteUp]
        var pitBoss: [String: PitBoss.Critique]
    }

    private var copy: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let copy = Copy(
            checkIns: pit.store.signed,
            book: pit.ledger.book,
            strategies: pit.playbook.book.strategies,
            tests: pit.playbook.book.tests,
            writeUps: pit.playbook.book.writeUps,
            pitBoss: pit.boss.critiques
        )
        return (try? encoder.encode(copy)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    private var what: [Phrase] {
        let all: [Phrase] = [.app("Delete"), .mine("every check-in, trade, account, strategy and note")]
        if pit.sync.isOn { return all + [.app("from this iPhone and from my \(Bundle.main.appName) account. What I shared or wrote on the website stays there until I delete it there.")] }
        if pit.sync.known != nil { return all + [.app("from this iPhone. I’m signed out, so the copy in my account stays.")] }
        return all + [.app("from this iPhone. \(Bundle.main.appName) has no copy to bring back. An older backup of this iPhone could still have one.")]
    }

    /// The account goes first. If it can't be reached, this iPhone keeps everything too.
    private func erase() {
        guard !working else { return }
        working = true
        Task {
            if await pit.sync.erase() { pit.erase() } else { failed = true; erasing = false }
            working = false
        }
    }

    var body: some View {
        if erasing {
            HoldPage(left: "My data", phrases: what,
                     label: "Hold to delete", cancel: { erasing = false }, done: erase)
        } else {
            Screen {
                TopBar(left: "My data") { Button("Done") { pit.page = .settings }.buttonStyle(Reach(.trailing)) }
            } content: {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if failed { Words([.mine("Couldn’t reach \(Bundle.main.appName), so nothing was deleted.")], size: 25) }
                        if pit.sync.isOn { Words([.app("What I write is on this iPhone"), .mine("and in my account.")], size: 62) } else {
                            Words([.app("What I write"), .mine("is on this iPhone.")], size: 62)
                            Words([.app("My sleep, my mood, my arguments and my trades aren’t sent to \(Bundle.main.appName), and they never reach the feed. If this iPhone backs up to iCloud or a computer, the journal is in that backup too. Without a backup, losing this iPhone loses the journal.")], size: 25)
                        }
                        if pit.boss.hasAgreed {
                            Words([.app("When I ask Pit Boss, the words it shows me go to \(Bundle.main.appName) and to Claude, an AI made by Anthropic. Its answers are only on this iPhone.")], size: 25)
                        }
                        Words([.app("\(Bundle.main.appName) is a journal. It places no trades and gives no advice.")], size: 25)
                    }
                    .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
                }
            } panel: {
                HStack {
                    ShareLink(item: copy) { Text("Save a copy").font(.pitBold(20)).frame(minHeight: 50) }
                    Spacer()
                    Plain(label: "Delete everything") { erasing = true }
                }
                Rule(faint: true)
            }
        }
    }
}
