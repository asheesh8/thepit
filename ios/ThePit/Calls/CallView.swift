import SwiftUI

/// The page of a call: who it is, how long, and everything I can do about it in one place.
struct CallView: View {
    @Environment(Pit.self) private var pit
    @State private var writing = false
    private var calls: Calls { pit.calls }

    var body: some View {
        if let call = calls.call {
            switch call.stage {
            case .incoming: Ringing(call: call)
            case .ended(let why): Ended(call: call, why: why)
            default: if writing { NotesPage { writing = false } } else { Talking(call: call) { writing = true } }
            }
        } else if let notes = calls.unsent.first {
            KeptNotes(notes: notes)
        }
    }
}

/// A page over the whole app, with its panel at the bottom.
struct CallPage<Top: View, Panel: View>: View {
    var question: String?
    @ViewBuilder let page: Top
    @ViewBuilder let panel: Panel

    var body: some View {
        GeometryReader { screen in
            VStack(spacing: 0) {
                page.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Tray(question: question) { panel }
            }
            .fitted(to: screen.size)
        }
        .foregroundStyle(Color.ink)
        .background(Color.paper.ignoresSafeArea())
    }
}

// MARK: Before and after

private struct Ringing: View {
    let call: Calls.Call
    @Environment(Pit.self) private var pit

    var body: some View {
        CallPage(question: "My camera stays off until I turn it on.") {
            Person(
                call: call,
                above: "\(Bundle.main.appName) call",
                phrases: [.mine(call.room.name), .app("is calling.")]
            )
        } panel: {
            HStack(spacing: 10) {
                PanelButton(label: "Not now", filled: false, height: 72) { pit.calls.decline() }
                PanelButton(label: "Answer", height: 72) { Task { await pit.calls.answer() } }
            }
            .padding(.vertical, 8)
        }
    }
}

private struct Ended: View {
    let call: Calls.Call
    let why: String
    @Environment(Pit.self) private var pit

    var body: some View {
        if why == Calls.unanswered {
            CallPage {
                VStack(spacing: 0) {
                    BackBar(to: pit.under, back: { pit.calls.dismiss() }) { EmptyView() }
                    Person(call: call, phrases: [.mine(call.room.name), .app("didn’t answer.")])
                }
            } panel: {
                HStack(spacing: 10) {
                    PanelButton(label: "Call again") { Task { await pit.calls.start(call.room) } }
                    PanelButton(label: "Message", filled: false) {
                        pit.calls.dismiss()
                        pit.openRoom(call.room.id)
                    }
                }
                .padding(.vertical, 8)
            }
        } else {
            CallPage {
                Person(call: call, phrases: [.mine(why)])
            } panel: {
                PanelButton(label: "Done") { pit.calls.dismiss() }.padding(.vertical, 8)
            }
        }
    }
}

/// Who it is, in words and with their face.
private struct Person: View {
    let call: Calls.Call
    var above: String?
    let phrases: [Phrase]
    @Environment(\.pitScale) private var scale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    if let above { Text(above).font(.pitLabel(17)).foregroundStyle(Color.soft) }
                    Words(phrases, size: phrases.count == 1 ? 40 : 56)
                }
                if !call.room.isGroup { Photo(name: call.room.name, address: call.room.photo, size: 200 * scale) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 24).padding(.trailing, 20).padding(.top, 44 * scale)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}
