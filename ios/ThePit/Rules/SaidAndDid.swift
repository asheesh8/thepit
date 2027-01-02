import Foundation

/// One line of a day: what I signed in the morning, beside what I did.
struct SaidAndDid: Identifiable, Equatable {
    let said: String
    let did: String
    var broke = false
    var id: String { said }

    /// Only what was signed is compared. A day without a check-in has one line.
    static func lines(checkIn: CheckIn?, closing: Closing?, trades: [Trade], minutesAway: Int?) -> [SaidAndDid] {
        guard let checkIn else { return [SaidAndDid(said: "No check-in", did: summary(trades))] }
        guard let setup = checkIn.waitingFor else {
            return [SaidAndDid(said: "Not trade", did: count(trades), broke: !trades.isEmpty)]
        }

        var lines: [SaidAndDid] = []
        if let stop = checkIn.stop { lines += against(stop, trades) }
        lines.append(waiting(for: setup, closing, trades))
        if let promise = checkIn.promise, trades.lostTwoInARow {
            lines.append(keeping(promise, minutesAway))
        }

        // I can say a limit broke when my trades don't show it, such as a stop I moved.
        if let outcome = closing?.outcome, closing?.keptLimits == false, !lines.contains(where: \.broke) {
            lines.append(SaidAndDid(said: "Keep my limits", did: outcome.label.capitalizedFirst, broke: true))
        }
        return lines
    }

    private static func against(_ stop: CheckIn.Stop, _ trades: [Trade]) -> [SaidAndDid] {
        let wentPast = Closing.broken(trades, stop: stop) == .pastLoss
        let tooMany = SaidAndDid(
            said: "\(stop.trades.of("trade")) at most",
            did: count(trades),
            broke: trades.count > stop.trades
        )
        guard !trades.isEmpty else { return [tooMany] }
        return [tooMany, SaidAndDid(said: "Lose \(stop.loss.dollars) at most", did: money(trades), broke: wentPast)]
    }

    private static func waiting(for setup: String, _ closing: Closing?, _ trades: [Trade]) -> SaidAndDid {
        let said = "Wait for \(setup)"
        if let waited = closing?.waited { return SaidAndDid(said: said, did: "It \(waited.label)") }
        guard !trades.isEmpty else { return SaidAndDid(said: said, did: "Didn’t log a trade") }

        let inPlan = trades.filter(\.inPlan).count
        if inPlan == 0 { return SaidAndDid(said: said, did: "Didn’t wait", broke: true) }
        if inPlan == trades.count { return SaidAndDid(said: said, did: inPlan == 1 ? "Waited" : "Waited every time") }
        return SaidAndDid(said: said, did: "Waited \(inPlan.times)", broke: true)
    }

    private static func keeping(_ promise: CheckIn.Promise, _ minutesAway: Int?) -> SaidAndDid {
        switch promise {
        case .walkAway:
            let said = "Walk away after two losses"
            guard let minutesAway else { return SaidAndDid(said: said, did: "Stopped there") }
            return SaidAndDid(
                said: said,
                did: "Back in \(max(1, minutesAway).of("minute"))",
                broke: minutesAway < CheckIn.walkMinutes
            )
        case .stopForDay:
            return SaidAndDid(
                said: "Stop after two losses",
                did: minutesAway == nil ? "Stopped" : "Kept trading",
                broke: minutesAway != nil
            )
        case .oneMicro:
            // A trade's size isn't asked for, so nobody can say from here whether it was smaller.
            let did = minutesAway == nil ? "Stopped there" : "I don’t log my size"
            return SaidAndDid(said: "Drop to one micro after two losses", did: did)
        }
    }

    private static func count(_ trades: [Trade]) -> String {
        trades.isEmpty ? "Didn’t log a trade" : "Took \(trades.count)"
    }

    private static func money(_ trades: [Trade]) -> String {
        let net = trades.net
        if net == 0 { return "Came out even" }
        return (net < 0 ? "Lost " : "Made ") + abs(net).dollars
    }

    private static func summary(_ trades: [Trade]) -> String {
        trades.isEmpty ? count(trades) : "\(count(trades)), \(money(trades).lowercased())"
    }
}

extension [Trade] {
    var lostTwoInARow: Bool { zip(self, dropFirst()).contains { $0.lost && $1.lost } }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
