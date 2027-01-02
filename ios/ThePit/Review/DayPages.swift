import SwiftUI

/// A day's trades, as steps against my stop and then as rows.
struct DayTradesView: View {
    let day: TradingDay
    @Environment(Pit.self) private var pit

    var body: some View {
        let trades = pit.ledger.trades(on: day)
        if trades.isEmpty {
            // The last one was just removed.
            Color.paper.onAppear { pit.page = .day(day) }
        } else {
            DayPage(day: day, title: "\(trades.count.of("trade")), \(trades.net.signedDollars)") {
                Block {
                    StepsView(steps: DaySteps(trades, stop: pit.checkIn(on: day)?.stop))
                        .padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 14)
                }
                Block {
                    ForEach(trades) { trade in
                        if trade.id != trades.first?.id { Hair() }
                        TradeRow(trade: trade) { pit.page = .trade(trade.id) }
                    }
                }
            }
        }
    }
}

/// What I signed on the morning of a past day.
struct DayCheckInView: View {
    let day: TradingDay
    @Environment(Pit.self) private var pit

    var body: some View {
        if let index = pit.store.signed.lastIndex(where: { $0.day == day }) {
            let checkIn = pit.store.signed[index]
            DayPage(day: day, title: "My check-in") {
                SignedSlip(checkIn: checkIn, number: index + 1)
                Block { NumbersLine(checkIn.sentence()) }
            }
        } else {
            Color.paper.onAppear { pit.page = .day(day) }
        }
    }
}

/// What I wrote when I closed a day.
struct ClosedView: View {
    let day: TradingDay
    @Environment(Pit.self) private var pit

    var body: some View {
        if let closing = pit.ledger.closing(day) {
            DayPage(day: day, title: "How I closed it") {
                Block {
                    ForEach(facts(closing)) { fact in
                        if fact.id != facts(closing).first?.id { Hair() }
                        BlockRow(name: fact.name, value: fact.value, style: .over)
                    }
                }
            }
        } else {
            Color.paper.onAppear { pit.page = .day(day) }
        }
    }

    private func facts(_ closing: Closing) -> [Fact] {
        var facts = [Fact(name: "I said I", value: closing.traded ? closing.kept?.label ?? "traded" : "didn’t trade")]
        if closing.traded, let logged = closing.outcome, logged != closing.kept {
            facts.append(Fact(name: "My trades say I", value: logged.label))
        }
        if let hit = closing.hit { facts.append(Fact(name: "It hit me", value: hit.label)) }
        if let goal = closing.goal, let note = closing.goalNote {
            facts.append(Fact(name: "I’d told myself", value: "\(note.unended), and I \(goal.label)"))
        }
        if !closing.note.isEmpty { facts.append(Fact(name: "Next time", value: closing.note)) }
        return facts
    }
}

/// The frame of a page that opens from a day and goes back to it.
private struct DayPage<Content: View>: View {
    let day: TradingDay
    let title: String
    @ViewBuilder var content: Content
    @Environment(Pit.self) private var pit

    var body: some View {
        Screen {
            BackBar(to: day.name) {
                pit.page = .day(day)
            } trailing: {
            }
            PageTitle(text: title)
        } content: {
            ScrollView { VStack(spacing: 12) { content }.padding(.vertical, 12) }.background(Color.ground)
        } panel: {
        }
    }
}
