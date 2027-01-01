import SwiftUI

/// What lines up with broken limits and lost trades, from every closed day. It counts, and never says why.
struct CheckInPatterns: View {
    let checkIns: [CheckIn]
    let closings: [Closing]
    let trades: [Trade]

    private var closedDays: Int { Pattern.days(checkIns, closings).count }

    var body: some View {
        Block {
            ForEach(mistakes, id: \.self) { mistake in
                NumbersLine(words(mistake))
                Hair()
            }
            if closedDays < Pattern.checkInsNeeded {
                NumbersLine([
                    .app("Not enough yet. I start comparing after"), .mine("\(Pattern.checkInsNeeded) closed days."),
                    .app("I have"), .mine("\(closedDays)."),
                ])
            } else {
                compared
            }
        }
        if closedDays >= Pattern.checkInsNeeded {
            Text("From all my closed days, \(closedDays) so far. They’re worked out on this iPhone.")
                .font(.pitLabel(15)).foregroundStyle(Color.soft)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 26)
        }
    }

    private var mistakes: [Pattern.Mistake] { Pattern.mistakes(trades) }

    private func words(_ mistake: Pattern.Mistake) -> [Phrase] {
        [
            .app("When I \(mistake.tag.label), I lost"), .mine("\(mistake.lost) of \(mistake.all)."),
            .app("On my other trades,"), .mine("\(mistake.otherLost) of \(mistake.otherAll)."),
        ]
    }

    @ViewBuilder private var compared: some View {
        let found = Pattern.find(checkIns, closings).prefix(3)
        if found.isEmpty {
            NumbersLine(nothingFound)
        } else {
            ForEach(found) { pattern in
                if pattern != found.first { Hair() }
                NumbersLine([
                    .app("\(pattern.when) I broke my limits on"),
                    .mine("\(pattern.broke) of \(pattern.days.of("day"))."),
                    .app(pattern.otherwise), .mine("\(pattern.otherBroke) of \(pattern.otherDays)."),
                ])
            }
            if let late = Pattern.late(trades) {
                Hair()
                NumbersLine([
                    .app("After 10:30 in New York I went off plan on"),
                    .mine("\(late.off) of \(late.all.of("trade"))."),
                    .app("Before that,"), .mine("\(late.earlyOff) of \(late.earlyAll)."),
                ])
            }
        }
    }

    private var nothingFound: [Phrase] {
        if let missing = Pattern.missing(checkIns, closings) {
            return [.app("Nothing stands out yet."), .mine(missing)]
        }
        return [.app("Nothing stands out. Sleep, mood and arguments haven’t lined up with broken limits.")]
    }
}
