import SwiftUI

/// One day: what they said on white, what they did on red.
struct DayView: View {
    let day: TradingDay
    @Environment(Pit.self) private var pit

    var body: some View {
        GeometryReader { screen in
            VStack(spacing: 0) {
                TopBar(left: "\(day.name), \(day.short)") {
                    Button("Done") { pit.page = .tabs }.frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                }
                GeometryReader { area in
                    ScrollView {
                        VStack(spacing: 0) {
                            half("What I said", said)
                            half("What I did", did)
                                .frame(maxHeight: .infinity, alignment: .top)
                                .foregroundStyle(.white)
                                .background(Color.pit)
                        }
                        .frame(minHeight: area.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .background { VStack(spacing: 0) { Color.white; Color.pit }.ignoresSafeArea(edges: .bottom) }
                }
            }
            .fitted(to: screen.size)
        }
        .foregroundStyle(Color.pit)
        .background(Color.white.ignoresSafeArea())
    }

    private func half(_ title: String, _ phrases: [Phrase]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.pitLabel(16)).accessibilityAddTraits(.isHeader)
            Words(phrases, size: 38)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 24).padding(.trailing, 20).padding(.top, 16).padding(.bottom, 26)
    }

    private var said: [Phrase] { pit.checkIn(on: day)?.said ?? [.app("I"), .mine("didn’t check in.")] }

    private var did: [Phrase] {
        let trades = pit.ledger.trades(on: day)
        guard let closing = pit.ledger.closing(day) else {
            return (trades.isEmpty ? [] : [.app("I traded"), .mine(trades.count.times + ".")]) + [.app("I"), .mine("never closed the day.")]
        }
        guard closing.traded else { return [.app("I"), .mine("didn’t trade."), .app("That counts.")] + next(closing) }
        var words: [Phrase] = []
        if trades.isEmpty {
            words = [.app("I traded and"), .mine((closing.kept?.label ?? "") + ".")]
        } else {
            words = [.app("I traded"), .mine(trades.count.times), .app("and"), .mine((closing.kept?.label ?? "") + ".")]
            let off = trades.filter { !$0.inPlan }.count
            if off > 0 { words += [.mine(off.of("trade")), .app(off == 1 ? "wasn’t in my plan." : "weren’t in my plan.")] }
        }
        if let hit = closing.hit { words += [.app("It hit me"), .mine(hit.label + ".")] }
        return words + next(closing)
    }

    private func next(_ closing: Closing) -> [Phrase] {
        closing.note.isEmpty ? [] : [.app("Next time,"), .mine(closing.note.hasSuffix(".") ? closing.note : closing.note + ".")]
    }
}

extension CheckIn {
    /// The morning in the past tense, short enough to read beside what happened.
    var said: [Phrase] {
        var words: [Phrase] = []
        if let sleep, let mood { words = [.app("I’d slept"), .mine(sleep.label), .app("and was"), .mine(mood.rawValue + ".")] }
        guard let waitingFor else { return words + [.app("I said I"), .mine("wouldn’t trade.")] }
        words += [.app("I’d wait for"), .mine(waitingFor + ".")]
        if let stop { words += [.app("I’d stop at"), .mine(stop.label + ".")] }
        if let promise { words += [.app("If I lost two in a row, I’d"), .mine(promise.words + ".")] }
        return words
    }
}
