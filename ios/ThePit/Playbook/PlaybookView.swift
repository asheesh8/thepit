import SwiftUI

/// The pages about strategies and testing. They open from Strategies, under Journal.
enum PlaybookPage: Equatable {
    case write
    case strategy(UUID)
    case line(UUID, Strategy.Line)
    case rename(UUID)
    case lines(UUID)
    case picture(UUID)
    /// Its other lines, then its trades and tests, then what the tests taught.
    case rest(UUID)
    case record(UUID)
    case taught(UUID)
    case testing(UUID)
    case test(UUID)
    case writeUp(UUID)
    /// Which strategy a trade belongs to.
    case link(UUID)
    case others
    case other(UUID)
    case report(Reported)
}

struct PlaybookView: View {
    let page: PlaybookPage

    var body: some View {
        switch page {
        case .rest(let id): RestOfStrategyPage(id: id)
        case .record(let id): RecordPage(id: id)
        case .taught(let id): TaughtPage(id: id)
        case .write: WriteStrategy()
        case .strategy(let id): StrategyPage(id: id)
        case .line(let id, let line): EditWords(id: id, line: line)
        case .rename(let id): EditWords(id: id, line: nil)
        case .lines(let id): MoreLines(id: id)
        case .picture(let id): PicturePage(id: id)
        case .testing(let id): TestingPage(id: id)
        case .test(let id): TestPage(id: id)
        case .writeUp(let id): WriteUpPage(id: id)
        case .link(let id): LinkPage(id: id)
        case .others: OthersPage()
        case .other(let id): OtherPage(id: id)
        case .report(let strategy): ReportStrategyPage(what: strategy)
        }
    }
}

extension Pit {
    func open(_ page: PlaybookPage) { self.page = .playbook(page) }
}

private struct LinkPage: View {
    let id: UUID
    @Environment(Pit.self) private var pit

    var body: some View {
        Asking(
            left: "",
            cancel: { pit.page = .moreOfTrade(id) },
            phrases: [.app("This trade was"), .blank],
            largest: 84
        ) {
            Tray(question: "Which of my strategies was it?") {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(pit.playbook.picks(pit.store.signed), id: \.self) { own in
                            Answer(label: own.name, size: 32, height: 58) { link(own.id) }
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: 340).fixedSize(horizontal: false, vertical: true)
                Answer(label: "none of them", size: 32, height: 58) { link(nil) }
            }
        }
    }

    private func link(_ strategy: UUID?) {
        pit.ledger.link(id, to: strategy)
        pit.page = .moreOfTrade(id)
    }
}
