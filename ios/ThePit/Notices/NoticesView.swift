import SwiftUI

/// What others did about me, all in one place, so it never has to interrupt.
struct NoticesView: View {
    @Environment(Pit.self) private var pit
    /// Where "new" began when the page opened, so the line doesn't move while reading.
    @State private var since = 0.0

    private var book: NoticeBook { pit.notices }

    var body: some View {
        let notices = book.notices ?? [], new = book.new(since: since)
        Screen {
            TopBar(left: "Notices") { Button("Done") { pit.page = .settings }.buttonStyle(Reach(.trailing)) }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Words(headline, size: 56).padding(.bottom, 22)
                    ForEach(NoticeLine.lines(new) + NoticeLine.lines(notices.filter { !new.contains($0) })) { line in
                        let notice = line.notice, new = notice.at.timeIntervalSince1970 > since
                        VStack(alignment: .leading, spacing: 6) {
                            Rule(faint: !new)
                            Words(line.others == 0 ? [.mine(notice.who), .app(notice.deed)] : [.mine(notice.who), .app("and \(line.others.of("other")) \(notice.deed)")], size: 26)
                            if let words = notice.words, !words.isEmpty { Words([.mine("“\(words)”")], size: 20) }
                            Text(notice.at, format: .relative(presentation: .named)).font(.pitLabel(15))
                        }
                        .padding(.bottom, 16)
                        .accessibilityElement(children: .combine)
                    }
                    if book.failed { Plain(label: "Try again") { Task { await load() } } }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
            .refreshable { await load() }
        } panel: {
            Plain(label: "What can interrupt me") { pit.page = .alerts }
            Rule(faint: true)
        }
        .task { await load(first: true) }
    }

    private var headline: [Phrase] {
        if book.failed { return [.app("I couldn’t get the notices."), .mine("Is there a connection?")] }
        guard let notices = book.notices else { return [.app("Looking for what’s new.")] }
        let new = book.new(since: since).count
        if notices.isEmpty { return [.app("When someone follows me or writes on my trades,"), .mine("it waits here.")] }
        return new == 0 ? [.app("Nothing new"), .mine("since I last looked.")] : [.mine(new.of("new thing")), .app("since I last looked.")]
    }

    private func load(first: Bool = false) async {
        if first { since = book.seen }
        await book.load()
        if first { since = book.seen }
        book.look()
    }
}

/// What may interrupt the trader.
struct AlertsView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let alerts = pit.alerts, choices = alerts.choices, signedIn = pit.sync.isOn
        Screen {
            TopBar(left: "What can interrupt me") { Button("Done") { pit.page = .settings }.buttonStyle(Reach(.trailing)) }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Words(sentence(choices, signedIn), size: 52)
                    if signedIn { Words([.app("Likes, comments and follows never interrupt. They wait under Notices.")], size: 25) }
                    if alerts.allowed == .no {
                        Button { if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) } } label: {
                            Words([.app("Notifications are off for \(Bundle.main.appName) on this iPhone."), .mine("Open Settings to turn them on.")], size: 25)
                        }
                        .buttonStyle(Pressed())
                    } else if signedIn, alerts.allowed == .yes, !alerts.reachable {
                        Words([.app("This test version only hears about calls and messages"), .mine("while it’s open.")], size: 25)
                    }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
        } panel: {
            if signedIn {
                row("Calls", choices.calls) { $0.calls.toggle() }
                row("Direct messages", choices.messages, asks: true) { $0.messages.toggle() }
                row("Group chats", choices.groups, asks: true) { $0.groups.toggle() }
            }
            row("Close the day, 4:15 PM", choices.close, asks: true) { $0.close.toggle() }
            if alerts.allowed == .unasked { Main(label: "Let \(Bundle.main.appName) notify me") { Task { await alerts.ask() } }.padding(.vertical, 10) }
        }
        .task { await alerts.look() }
    }

    private func sentence(_ choices: Alerts.Choices, _ signedIn: Bool) -> [Phrase] {
        var on: [String] = []
        if signedIn {
            if choices.calls { on.append("calls") }
            if choices.messages { on.append("direct messages") }
            if choices.groups { on.append("group chats") }
        }
        if choices.close { on.append("a reminder to close the day") }
        return on.isEmpty ? [.app("I’m interrupted by"), .mine("nothing.")] : [.app("I’m interrupted by"), .mine(on.formatted(.list(type: .and).locale(Locale(identifier: "en_US"))) + ".")]
    }

    private func row(_ label: String, _ on: Bool, asks: Bool = false, _ change: @escaping (inout Alerts.Choices) -> Void) -> some View {
        Button {
            pit.alerts.set(change)
            pit.remind()
            if asks, !on, pit.alerts.allowed == .unasked { Task { await pit.alerts.ask() } }
        } label: {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(label).font(on ? .pitBold(28) : .custom(PitFont.regular, fixedSize: 28)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 12)
                    Text(on ? "on" : "off").font(.pitLabel(18))
                }
                .frame(minHeight: 52)
                Rule(faint: true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityLabel(label)
        .accessibilityValue(on ? "on" : "off")
    }
}
