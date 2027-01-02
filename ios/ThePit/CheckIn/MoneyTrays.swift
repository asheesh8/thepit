import SwiftUI

/// Room left: filled in from the last account used, and the trader confirms it.
struct RoomTray: View {
    let accounts: [Account]
    let done: (Account) -> Void

    private enum Mode { case confirm, edit, pick }
    @State private var mode: Mode
    @State private var name: String
    @State private var amount: String
    @FocusState private var focus: Field?
    @Environment(\.pitScale) private var scale
    @Environment(\.pitWidth) private var width
    private enum Field { case name, amount }

    init(accounts: [Account], done: @escaping (Account) -> Void) {
        self.accounts = accounts
        self.done = done
        _mode = State(initialValue: accounts.isEmpty ? .edit : .confirm)
        _name = State(initialValue: accounts.first?.name ?? "")
        _amount = State(initialValue: accounts.first.map { String($0.room) } ?? "")
    }

    private var typed: Account? {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, let room = Int(amount), room > 0 else { return nil }
        return Account(name: name, room: room)
    }

    var body: some View {
        switch mode {
        case .confirm:
            Tray(question: "Is this the room you have left on \(name)?") {
                BigNumber(text: accounts[0].room.dollars, size: 124 * scale, width: width)
                    .modifier(Arrives())
                    .padding(.bottom, 16)
                Main(label: "Yes, \(accounts[0].room.dollars) left") { done(accounts[0]) }
                HStack {
                    Plain(label: "Fix the balance") {
                        amount = ""
                        mode = .edit
                        focus = .amount
                    }
                    Spacer(minLength: 24)
                    Plain(label: "Other account") {
                        if accounts.count > 1 { mode = .pick } else { startNew() }
                    }
                }
            }
        case .pick:
            Tray(question: "Which account?") {
                ForEach(accounts.dropFirst().prefix(4), id: \.self) { account in
                    Answer(label: "\(account.name), \(account.room.dollars)", size: 30, height: 58) { done(account) }
                }
                Answer(label: "A new account", size: 30, height: 58) { startNew() }
            }
        case .edit:
            Tray(
                question: "How many dollars before the account fails?"
                    + (accounts.contains { $0.name == name } ? "" : " You’ll set its rules later.")
            ) {
                PitField(label: "Account name", text: $name, focus: $focus, field: .name).submitLabel(.next).onSubmit {
                    focus = .amount
                }
                PitField(label: "Dollars left", text: $amount, focus: $focus, field: .amount).keyboardType(.numberPad)
                    .onChange(of: amount) { _, new in
                        let digits = String(new.filter(\.isNumber).prefix(7))
                        if digits != new { amount = digits }
                    }
                Main(label: typed.map { "\($0.room.dollars) left" } ?? "Continue") { if let typed { done(typed) } }
                    .disabled(typed == nil)
                    .padding(.top, 14)
                    .padding(.bottom, 8)
            }
        }
    }

    private func startNew() {
        name = ""
        amount = ""
        mode = .edit
        focus = .name
    }

}

/// One line to type on.
private struct PitField<Field: Hashable>: View {
    let label: String
    @Binding var text: String
    let focus: FocusState<Field?>.Binding
    let field: Field

    var body: some View {
        VStack(spacing: 0) {
            TextField("", text: $text, prompt: Text(label).foregroundStyle(Color.panelInk.opacity(0.72)))
                .font(.pitBold(32))
                .tint(Color.panelMark)
                .focused(focus, equals: field)
                .autocorrectionDisabled()
                .frame(minHeight: 56)
                .accessibilityLabel(label)
            Rectangle().frame(height: 2)
        }
    }
}

/// The day's stop. It can never be more than the room left.
struct StopTray: View {
    let room: Int
    let note: String
    let done: (CheckIn.Stop) -> Void
    @State private var loss: Int
    @State private var trades: Int
    /// They tapped a number to type it.
    @State private var typing = false
    @State private var lossText = ""
    @State private var tradesText = ""
    @FocusState private var focus: Field?
    private enum Field { case loss, trades }
    private static let mostTrades = 20

    init(room: Int, start: CheckIn.Stop?, note: String, done: @escaping (CheckIn.Stop) -> Void) {
        self.room = room
        self.note = note
        self.done = done
        _loss = State(initialValue: min(start?.loss ?? 0, room))
        _trades = State(initialValue: start?.trades ?? 0)
    }

    var body: some View {
        let stop = CheckIn.Stop(loss: loss, trades: trades)
        let ready = loss > 0 && trades > 0
        Tray(question: "Where do you stop today?" + note) {
            if typing {
                PitField(label: "Most you can lose", text: $lossText, focus: $focus, field: .loss).keyboardType(
                    .numberPad
                )
                .onChange(of: lossText) { _, new in loss = min(number(new), room) }
                PitField(label: "Most trades", text: $tradesText, focus: $focus, field: .trades).keyboardType(
                    .numberPad
                )
                .onChange(of: tradesText) { _, new in trades = min(number(new), Self.mostTrades) }
            } else {
                HStack(alignment: .top, spacing: 24) {
                    Counter(
                        value: loss,
                        shown: loss.dollars,
                        caption: "most you can lose",
                        step: 50,
                        range: 0...room,
                        type: { type(.loss) }
                    ) { loss = $0 }
                    Counter(
                        value: trades,
                        shown: "\(trades)",
                        caption: "most trades",
                        step: 1,
                        range: 0...Self.mostTrades,
                        type: { type(.trades) }
                    ) { trades = $0 }
                }
                .modifier(Arrives())
            }
            Main(label: ready ? "Stop at \(stop.label)" : "Continue") { done(stop) }
                .disabled(!ready)
                .padding(.top, 14)
                .padding(.bottom, 8)
        }
    }

    private func number(_ text: String) -> Int { Int(String(text.filter(\.isNumber).prefix(7))) ?? 0 }

    /// The tapped number starts empty, and the other keeps its value.
    private func type(_ field: Field) {
        lossText = field == .loss || loss == 0 ? "" : String(loss)
        tradesText = field == .trades || trades == 0 ? "" : String(trades)
        typing = true
        focus = field
    }
}
