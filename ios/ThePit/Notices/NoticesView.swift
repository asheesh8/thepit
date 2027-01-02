import SwiftUI

/// Opens Notices from the top of a tab. A small red square says something is new.
struct NoticesBell: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        if pit.sync.isOn {
            let new = !pit.notices.new().isEmpty
            Button {
                pit.page = .notices
            } label: {
                SymbolPicture(symbol: .notices, size: 21)
                    .overlay(alignment: .topTrailing) {
                        if new { Color.mark.frame(width: 9, height: 9).offset(x: 4, y: -3) }
                    }
            }
            .buttonStyle(Reach(.center))
            .accessibilityLabel(new ? "Notices, something new" : "Notices")
        }
    }
}

/// What others did about me, all in one place, so it never has to interrupt.
struct NoticesView: View {
    @Environment(Pit.self) private var pit
    /// Where "new" began when the page opened, so nothing moves while reading.
    @State private var since = 0.0

    private var book: NoticeBook { pit.notices }

    var body: some View {
        let notices = book.notices ?? []
        let new = book.new(since: since)
        Screen {
            VStack(spacing: 0) {
                BackBar(to: pit.under, back: { pit.page = .tabs }) {
                    Button("What can interrupt me") { pit.page = .alerts(fromNotices: true) }.buttonStyle(
                        Reach(.trailing)
                    )
                }
                TitleBar(title: "Notices") { EmptyView() }
                Hair()
            }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if book.failed {
                        quiet("I couldn’t get the notices. Is there a connection?")
                        Block { BlockRow(name: "Try again") { Task { await load() } } }
                    } else if book.notices == nil {
                        quiet("Looking for what’s new.")
                    } else if notices.isEmpty {
                        quiet("When someone follows me or writes on my trades, it waits here.")
                    }
                    list("New", new)
                    list("Earlier", notices.filter { !new.contains($0) })
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
            .refreshable { await load() }
        } panel: {
            EmptyView()
        }
        .task { await load(first: true) }
    }

    private func quiet(_ words: String) -> some View {
        Text(words).font(.pitLabel(17)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 26)
    }

    @ViewBuilder private func list(_ title: String, _ notices: [Notice]) -> some View {
        if !notices.isEmpty {
            BlockTitle(title: title)
            Block {
                let lines = NoticeLine.lines(notices)
                ForEach(lines) { line in
                    if line != lines.first { Hair() }
                    if let target = line.notice.target, pit.floor.service != nil {
                        Button {
                            pit.show(.floor)
                            pit.floor.path = [.init(.item(target))]
                        } label: {
                            NoticeRow(line: line)
                        }.buttonStyle(Pressed())
                    } else {
                        NoticeRow(line: line)
                    }
                }
            }
            .padding(.bottom, 8)
        }
    }

    private func load(first: Bool = false) async {
        if first { since = book.seen }
        await book.load()
        if first { since = book.seen }
        book.look()
    }
}

private struct NoticeRow: View {
    let line: NoticeLine

    var body: some View {
        let notice = line.notice
        HStack(alignment: .top, spacing: 12) {
            Photo(name: notice.who, address: notice.photo, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                (Text(notice.who).font(.pitButton(18))
                    + Text(line.others == 0 ? " \(notice.deed)" : " and \(line.others.of("other")) \(notice.deed)")
                    .font(.custom(PitFont.regular, size: 18, relativeTo: .body)))
                if let words = notice.words, !words.isEmpty {
                    Text(words).font(.pitLabel(16)).foregroundStyle(Color.soft).lineLimit(2)
                }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(notice.at.onTheFloor).font(.pitLabel(14)).foregroundStyle(Color.soft).padding(.top, 3)
        }
        .padding(14)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// What may interrupt the trader.
struct AlertsView: View {
    var fromNotices = false
    @Environment(Pit.self) private var pit

    var body: some View {
        let alerts = pit.alerts
        let choices = alerts.choices
        let signedIn = pit.sync.isOn
        Screen {
            VStack(spacing: 0) {
                BackBar(
                    to: fromNotices ? "Notices" : "Settings",
                    back: { pit.page = fromNotices ? .notices : .settings }
                ) { EmptyView() }
                TitleBar(title: "What can interrupt me") { EmptyView() }
                Hair()
            }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if alerts.allowed != .yes { notAllowedYet }
                    Block {
                        if signedIn {
                            row("Calls", "Rings like a phone call.", choices.calls, needsPermission: false) {
                                $0.calls.toggle()
                            }
                            Hair()
                            row("Direct messages", "From people who follow me back.", choices.messages) {
                                $0.messages.toggle()
                            }
                            Hair()
                            row("Group chats", "Every message in my groups.", choices.groups) { $0.groups.toggle() }
                            Hair()
                        }
                        row("Close the day", "4:15 PM New York, if it’s still open.", choices.close) {
                            $0.close.toggle()
                        }
                    }
                    if signedIn { quiet("Props, replies and follows never interrupt. They wait under the bell.") }
                    if signedIn, alerts.allowed == .yes, !alerts.reachable {
                        quiet("This test version only hears about calls and messages while it’s open.")
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
            if alerts.allowed == .unasked {
                PanelButton(label: "Let \(Bundle.main.appName) notify me") { Task { await alerts.ask() } }.padding(
                    .bottom,
                    12
                )
            }
        }
        .task { await alerts.look() }
    }

    /// The switches keep what I chose, so this says why most of them do nothing for now. Calls are different: they
    /// come through the iPhone's own phone screen, which needs no permission.
    @ViewBuilder private var notAllowedYet: some View {
        let callsCanRing = pit.sync.isOn && pit.alerts.choices.calls
        quiet(
            callsCanRing
                ? "Only calls can interrupt me yet. My iPhone has to allow the rest first."
                : "Nothing can interrupt me yet. My iPhone has to allow it first."
        )
        if pit.alerts.allowed == .no {
            Block { BlockRow(name: "Allow it in the iPhone’s Settings", action: openPhoneSettings) }
        }
    }

    private func openPhoneSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func quiet(_ words: String) -> some View {
        Text(words).font(.pitLabel(15)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 26)
    }

    private func row(
        _ label: String,
        _ about: String,
        _ on: Bool,
        needsPermission: Bool = true,
        _ change: @escaping (inout Alerts.Choices) -> Void
    ) -> some View {
        let isWaiting = needsPermission && pit.alerts.allowed != .yes
        return Button {
            pit.alerts.set(change)
            pit.remind()
            if needsPermission, !on, pit.alerts.allowed == .unasked { Task { await pit.alerts.ask() } }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(label).font(.pitButton(18))
                    Text(about).font(.pitLabel(15)).foregroundStyle(Color.soft)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 0) {
                    half("Off", isChosen: !on, isWaiting: isWaiting)
                    half("On", isChosen: on, isWaiting: isWaiting)
                }
                .overlay { Rectangle().strokeBorder(isWaiting ? Color.soft : .ink, lineWidth: 1) }
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityLabel(label).accessibilityValue(on ? "on" : "off")
        .accessibilityHint(isWaiting ? "\(about) Waits until my iPhone allows it." : about)
    }

    /// While the iPhone hasn't allowed it yet, the chosen half is a gray block instead of a black one.
    private func half(_ word: String, isChosen: Bool, isWaiting: Bool) -> some View {
        let ink: Color = isWaiting ? (isChosen ? .ink : .soft) : (isChosen ? .onInk : .ink)
        let block: Color = isChosen ? (isWaiting ? .line : .on) : .card
        return Text(word)
            .font(.custom(PitFont.bold, fixedSize: 15))
            .foregroundStyle(ink)
            .frame(width: 42, height: 34)
            .background(block)
    }
}
