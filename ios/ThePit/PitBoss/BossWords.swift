import Foundation

/// Exactly what Pit Boss gets, in the trader's own sentence. The page shows these words and sends these words.
/// Check-in answers about sleep, mood, arguments and being sober or sick are left out, and so are account names
/// and how the day hit them at the close.
extension Pit {
    /// Empty when there is nothing to ask about: the trade is gone, or the day isn't closed.
    func wordsForPitBoss(about subject: PitBoss.Subject) -> [Phrase] {
        switch subject {
        case .trade(let id):
            guard let trade = ledger.book.trades.first(where: { $0.id == id }) else { return [] }
            return words(about: trade)
        case .day(let day):
            return words(about: day)
        }
    }

    private func words(about trade: Trade) -> [Phrase] {
        let plan = signedPlan(for: trade.day)
        let dayTrades = ledger.trades(on: trade.day)
        guard let index = dayTrades.firstIndex(where: { $0.id == trade.id }) else {
            return plan + trade.wordsForPitBoss
        }

        let time = trade.at.formatted(date: .omitted, time: .shortened)
        let place: [Phrase] = [
            .app("I logged it at"), .mine("\(time),"),
            .app("trade"), .mine("\(index + 1) of \(dayTrades.count)"), .app("that day."),
        ]
        let before = index > 0 ? resultBefore(dayTrades[index - 1]) : []
        return plan + trade.wordsForPitBoss + before + place
    }

    /// Losing the trade before is often why the next one was chased.
    private func resultBefore(_ trade: Trade) -> [Phrase] {
        let amount = abs(trade.result).dollars
        let result =
            if trade.result == 0 {
                "broke even."
            } else if trade.lost {
                "lost \(amount)."
            } else {
                "made \(amount)."
            }
        return [.app("The trade before it"), .mine(result)]
    }

    /// A very long day is cut at the end, and says so, because the server reads only so much.
    private func words(about day: TradingDay) -> [Phrase] {
        guard let closing = ledger.closing(day) else { return [] }
        let trades = ledger.trades(on: day)
        for shownCount in stride(from: trades.count, through: 0, by: -1) {
            let words =
                signedPlan(for: day)
                + whatWasTraded(trades, showing: shownCount, closing: closing)
                + closing.wordsForPitBoss
            if words.spoken.utf16.count <= PitBoss.characterLimit { return words }
        }
        return []
    }

    private func whatWasTraded(_ trades: [Trade], showing shownCount: Int, closing: Closing) -> [Phrase] {
        guard !trades.isEmpty else {
            var words: [Phrase] =
                closing.traded
                ? [.app("I traded, and didn’t log it.")]
                : [.app("I"), .mine("didn’t trade.")]
            if let waited = closing.waited { words += [.app("My setup"), .mine("\(waited.label).")] }
            return words
        }

        var words: [Phrase] = [.app("I traded"), .mine("\(trades.count.times).")]
        words += trades.prefix(shownCount).flatMap(\.wordsForPitBoss)
        let leftOut = Array(trades.dropFirst(shownCount))
        if !leftOut.isEmpty {
            words += [
                .app("After that I took"), .mine("\(leftOut.count.of("more trade")),"),
                .app("for"), .mine("\(leftOut.net.signedDollars)."),
            ]
        }
        return words
    }

    private func signedPlan(for day: TradingDay) -> [Phrase] {
        checkIn(on: day)?.planForPitBoss ?? [.app("I"), .mine("didn’t check in.")]
    }
}

private extension Trade {
    var wordsForPitBoss: [Phrase] {
        guard !note.isEmpty else { return sentence }
        return sentence + [.app("My note:"), .mine(note.ended)]
    }
}

private extension Closing {
    var wordsForPitBoss: [Phrase] {
        var words: [Phrase] = []
        if !result.isEmpty { words += [.app("At the close, I")] + result }
        if let goalNote, let goal {
            words += [.app("I’d told myself"), .mine("\(goalNote.unended),"), .app("and"), .mine("\(goal.label).")]
        }
        if !note.isEmpty { words += [.app("Next time,"), .mine(note.ended)] }
        return words
    }
}

private extension CheckIn {
    /// The plan signed that morning, and nothing about how they were.
    var planForPitBoss: [Phrase] {
        guard let waitingFor else { return [.app("I said I"), .mine("wouldn’t trade.")] }
        var words: [Phrase] = [
            .app("I said I’d wait for"), .mine("\(waitingFor),"),
            .app("then a"), .mine("\(entryMinutes)-minute entry."),
        ]
        if let stop { words += [.app("I’d stop at"), .mine("\(stop.label).")] }
        if let promise { words += [.app("If I lost two in a row, I’d"), .mine("\(promise.words).")] }
        return words
    }
}
