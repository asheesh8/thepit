import Foundation

/// Exactly what Pit Boss gets, in the trader's own sentence. The page shows these words and sends these words.
/// Check-in answers about sleep, mood, arguments and being sober or sick are left out, and so are account names.
extension Pit {
    func words(for subject: PitBoss.Subject) -> [Phrase] {
        switch subject {
        case .trade(let id): ledger.book.trades.first { $0.id == id }.map(words(for:)) ?? []
        case .day(let day): words(for: day)
        }
    }

    private func words(for trade: Trade) -> [Phrase] {
        let day = ledger.trades(on: trade.day)
        var words = checkIn(on: trade.day)?.morning ?? [.app("I"), .mine("didn’t check in.")]
        words += told(trade)
        guard let i = day.firstIndex(where: { $0.id == trade.id }) else { return words }
        if i > 0 {
            let before = day[i - 1]
            words += [.app("The trade before it"), .mine(before.result == 0 ? "broke even." : "\(before.lost ? "lost" : "made") \(abs(before.result).dollars).")]
        }
        return words + [.app("I logged it at"), .mine(trade.at.formatted(date: .omitted, time: .shortened) + ","),
                        .app("trade"), .mine("\(i + 1) of \(day.count)"), .app("that day.")]
    }

    private func words(for day: TradingDay) -> [Phrase] {
        let trades = ledger.trades(on: day)
        // A very long day is cut at the end, and says so.
        for shown in stride(from: trades.count, through: 0, by: -1) {
            let words = words(for: day, trades, shown)
            if words.spoken.utf16.count <= PitBoss.limit { return words }
        }
        return []
    }

    private func words(for day: TradingDay, _ trades: [Trade], _ shown: Int) -> [Phrase] {
        var words = checkIn(on: day)?.morning ?? [.app("I"), .mine("didn’t check in.")]
        guard let closing = ledger.closing(day) else { return [] }
        if trades.isEmpty {
            words += closing.traded ? [.app("I traded, and didn’t log it.")] : [.app("I"), .mine("didn’t trade.")]
            if let waited = closing.waited { words += [.app("My setup"), .mine(waited.label + ".")] }
        } else {
            words += [.app("I traded"), .mine(trades.count.times + ".")]
            for trade in trades.prefix(shown) { words += told(trade) }
            let left = trades.dropFirst(shown)
            if !left.isEmpty { words += [.app("After that I took"), .mine(left.count.of("more trade") + ","), .app("for"), .mine(Array(left).net.signedDollars + ".")] }
        }
        if !closing.result.isEmpty { words += [.app("At the close, I")] + closing.result }
        if let hit = closing.hit { words += [.app("It hit me"), .mine(hit.label + ".")] }
        if let note = closing.goalNote, let goal = closing.goal { words += [.app("I’d told myself"), .mine("\(note.unended),"), .app("and"), .mine(goal.label + ".")] }
        if !closing.note.isEmpty { words += [.app("Next time,"), .mine(closing.note.ended)] }
        return words
    }

    private func told(_ trade: Trade) -> [Phrase] {
        trade.sentence + (trade.note.isEmpty ? [] : [.app("My note:"), .mine(trade.note.ended)])
    }
}

extension CheckIn {
    /// The plan signed that morning, and nothing about how they were.
    var morning: [Phrase] {
        guard let waitingFor else { return [.app("I said I"), .mine("wouldn’t trade.")] }
        var words: [Phrase] = [.app("I said I’d wait for"), .mine(waitingFor + ",")]
        words += [.app("then a"), .mine("\(entryMinutes)-minute entry.")]
        if let stop { words += [.app("I’d stop at"), .mine(stop.label + ".")] }
        if let promise { words += [.app("If I lost two in a row, I’d"), .mine(promise.words + ".")] }
        return words
    }
}
