import SwiftUI

/// What others did about me, all in one place, so it never has to interrupt.
struct NoticesView: View {
    @Environment(Pit.self) private var pit
    @AppStorage("notices.seen") private var seen = 0.0
    @State private var notices: [Notice]?
    @State private var failed = false
    /// Where "new" began when the page opened, so the line doesn't move while reading.
    @State private var since = 0.0

    var body: some View {
        Screen {
            TopBar(left: "Notices") { Button("Done") { pit.page = .settings }.frame(minWidth: 44, minHeight: 44, alignment: .trailing) }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Words(headline, size: 56).padding(.bottom, 22)
                    ForEach(notices ?? []) { notice in
                        let new = notice.at.timeIntervalSince1970 > since
                        VStack(alignment: .leading, spacing: 6) {
                            Rule(faint: !new)
                            Words([.mine("@" + notice.who), .app(notice.deed)], size: 26)
                            if let words = notice.words, !words.isEmpty { Words([.mine("“\(words)”")], size: 20) }
                            Text(notice.at, format: .relative(presentation: .named)).font(.pitLabel(15))
                        }
                        .padding(.bottom, 16)
                        .accessibilityElement(children: .combine)
                    }
                    if failed { Plain(label: "Try again") { Task { await load() } } }
                }
                .padding(.leading, 24).padding(.trailing, 20).padding(.bottom, 24)
            }
            .refreshable { await load() }
        } panel: {
            Plain(label: "What can interrupt me") { pit.page = .alerts }
            Rule(faint: true)
        }
        .task { since = seen; await load() }
    }

    private var headline: [Phrase] {
        if failed { return [.app("I couldn’t get the notices."), .mine("Is there a connection?")] }
        guard let notices else { return [.app("Looking for what’s new.")] }
        let new = notices.filter { $0.at.timeIntervalSince1970 > since }.count
        if notices.isEmpty { return [.app("When someone follows me or writes on my trades,"), .mine("it waits here.")] }
        return new == 0 ? [.app("Nothing new"), .mine("since I last looked.")] : [.mine(new.of("new thing")), .app("since I last looked.")]
    }

    private func load() async {
        do {
            let found = try await pit.sync.asking { try await $0.notices($1) }
            notices = found
            failed = false
            if let newest = found.first { seen = max(seen, newest.at.timeIntervalSince1970) }
        } catch { failed = notices == nil }
    }
}

/// What may interrupt the trader.
struct AlertsView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        let alerts = pit.alerts, choices = alerts.choices, signedIn = pit.sync.isOn
        Screen {
            TopBar(left: "What can interrupt me") { Button("Done") { pit.page = .settings }.frame(minWidth: 44, minHeight: 44, alignment: .trailing) }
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
