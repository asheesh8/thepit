import SwiftUI

// How the Floor moves. Nothing grows, shrinks or slides as a whole page. What was tapped travels to its new place
// at the same size, the rest fades in around it, and going back runs the same way in reverse.

private struct HereKey: EnvironmentKey { static let defaultValue = true }
private struct StopKey: EnvironmentKey { static let defaultValue: Floor.Stop? = nil }
private struct LeaveKey: EnvironmentKey { static let defaultValue: () -> Void = {} }
extension EnvironmentValues {
    /// The page has arrived. False while it is on its way in or out.
    var here: Bool {
        get { self[HereKey.self] }
        set { self[HereKey.self] = newValue }
    }
    var stop: Floor.Stop? {
        get { self[StopKey.self] }
        set { self[StopKey.self] = newValue }
    }
    /// Goes back to the page before.
    var leave: () -> Void {
        get { self[LeaveKey.self] }
        set { self[LeaveKey.self] = newValue }
    }
}

extension Animation {
    /// Quick to start and slow to rest.
    static let settle = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.5)
}

/// The page before is gone before the words of the next one come, so two pages are never read through each other.
private struct Clears: ViewModifier {
    let here: Bool
    func body(content: Content) -> some View { content.opacity(here ? 1 : 0).animation(here ? .easeOut(duration: 0.12) : .easeIn(duration: 0.16).delay(0.12), value: here) }
}
private struct Comes: ViewModifier {
    let here: Bool
    func body(content: Content) -> some View { content.opacity(here ? 1 : 0).animation(here ? .easeOut(duration: 0.3).delay(0.1) : .easeIn(duration: 0.12), value: here) }
}

extension AnyTransition {
    /// What was there goes before what comes is read.
    static var turn: AnyTransition { .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.3).delay(0.12)), removal: .opacity.animation(.easeIn(duration: 0.12))) }
}

/// Holds one page over the feed, and brings it in and out.
struct Arriving<Content: View>: View {
    let stop: Floor.Stop
    @ViewBuilder var content: Content
    @Environment(Pit.self) private var pit
    @State private var here = false
    @State private var leaving = false

    var body: some View {
        content
            .background { Color.paper.modifier(Clears(here: here)).ignoresSafeArea() }
            .environment(\.here, here)
            .environment(\.stop, stop)
            .environment(\.leave, leave)
            // One turn later, so the page knows where its parts are before they move.
            .task { try? await Task.sleep(for: .milliseconds(20)); withAnimation(.settle) { here = true } }
    }

    private func leave() {
        guard !leaving else { return }
        leaving = true
        pit.floor.panel = stop.panel ?? pit.floor.panel
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation(.settle) { here = false }
        Task { try? await Task.sleep(for: .milliseconds(500)); pit.floor.path.removeAll { $0.id == stop.id } }
    }
}

/// What was tapped: it starts where it was and goes to where it belongs.
struct Lead: ViewModifier {
    @Environment(\.here) private var here
    @Environment(\.stop) private var stop
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var place: CGPoint?

    func body(content: Content) -> some View {
        let from = still ? nil : stop?.from
        let way = from.flatMap { from in place.map { CGSize(width: from.x - $0.x, height: from.y - $0.y) } }
        content
            .offset(here ? .zero : way ?? .zero)
            .opacity(here || way != nil ? 1 : 0)
            .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { place = $0 }
    }
}

/// Everything else on a page fades in, a little below where it ends up.
struct Settles: ViewModifier {
    var by: CGFloat = 14
    @Environment(\.here) private var here
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View { content.offset(y: here || still ? 0 : by).modifier(Comes(here: here)) }
}

/// The top of an open page: the way back, named, and what can be done about the page under three squares.
struct FloorBar<Choices: View>: View {
    /// For a page behind a row. A post or someone's page already shows what it is.
    var title: String?
    /// Nothing can be done until the page is here.
    var more = true
    @ViewBuilder var choices: Choices
    @Environment(Pit.self) private var pit
    @Environment(\.stop) private var stop
    @Environment(\.leave) private var leave

    var body: some View {
        VStack(spacing: 0) {
            BackBar(to: pit.floor.under(stop), back: leave) { if more { MoreMenu { choices } } }
            if let title { FloorTitle(text: title) }
            Hair()
        }
        .modifier(Settles(by: 0))
    }
}

extension FloorBar where Choices == EmptyView {
    init(title: String? = nil) { self.init(title: title, more: false) { EmptyView() } }
}

/// The name of an opened page on the Floor, under the way back. A name can be long, so it takes the lines it needs.
struct FloorTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.pitBold(34)).tracking(-1)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24).padding(.bottom, 10)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The ground an open page's blocks stand on.
struct Grounded: ViewModifier { func body(content: Content) -> some View { content.background { Color.ground.modifier(Settles(by: 0)) } } }

/// The space above whatever the panel holds.
enum TrayRoom {
    static let standard: CGFloat = 16
    /// For a page with no button of its own. More would leave an unpainted strip above the tabs.
    static let tabsAlone: CGFloat = 2
}

/// The panel on the Floor. It grows or shrinks from where it was on the page before.
struct FloorTray<Content: View>: View {
    var tabs = true
    /// Only as tall as the tabs, with what it holds left standing where it was.
    var snug = false
    var room = TrayRoom.standard
    @ViewBuilder var content: Content
    @Environment(Pit.self) private var pit
    @Environment(\.here) private var here
    @Environment(\.stop) private var stop
    @Environment(\.pitScale) private var scale
    @State private var top: CGFloat?
    /// How tall the content is, so the panel can stand below it.
    @State private var tall: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) { content }.modifier(Comes(here: here))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
            if tabs { TabWords() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, room)
        .padding(.bottom, scale < 0.9 ? 12 : 4)
        .foregroundStyle(Color.panelInk)
        .background(alignment: .bottom) {
            Color.panel
                .overlay(alignment: .top) { Color.panelLine.frame(height: 1) }
                .padding(.top, here ? lower : inset)
                .ignoresSafeArea(edges: .bottom)
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { new in
            top = new
            if here { pit.floor.panel = new + lower }
        }
        .onChange(of: here) { if here, let top { pit.floor.panel = top + lower } }
        .onChange(of: snug) { if here, let top { pit.floor.panel = top + lower } }
    }

    /// Nothing in it moves when the panel is only as tall as the tabs: its top comes down behind what it held.
    private var lower: CGFloat { snug ? tall + room - 2 : 0 }
    /// How far below or above its own top the red starts while the page comes in.
    private var inset: CGFloat { stop?.panel.flatMap { old in top.map { old - $0 } } ?? 0 }
}

/// Covers the bottom share of whatever it masks, and can move.
struct Filling: Shape {
    var amount: CGFloat
    var animatableData: CGFloat { get { amount } set { amount = newValue } }
    func path(in rect: CGRect) -> Path { Path(CGRect(x: rect.minX, y: rect.maxY - rect.height * amount, width: rect.width, height: rect.height * amount)) }
}

/// A symbol with its words or count after it. Nothing counted yet leaves the symbol alone.
struct SymbolAndWords: View {
    let symbol: Symbol?
    let words: String
    var size: CGFloat = 16
    var isFilled = false

    var body: some View {
        HStack(spacing: 7) {
            if let symbol { SymbolPicture(symbol: symbol, size: size + 2, isFilled: isFilled, grows: true) }
            if !words.isEmpty {
                Text(words)
                    .font(.pitButton(size)).lineLimit(1).minimumScaleFactor(0.7).monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.3), value: words)
            }
        }
    }
}

/// A box that fills from the bottom when it is on, the way the page fills when a day is signed.
struct FillButton: View {
    let label: String
    /// Stands before the words, and is solid while the box is filled.
    var symbol: Symbol?
    /// What is read out, where a symbol and a count don't say enough by themselves.
    var spoken: String?
    let on: Bool
    var ink = Color.ink, paper = Color.paper
    var size: CGFloat = 17
    var height: CGFloat = 44
    var wide = false
    /// For a box that is filled because it matters most, not because it is on.
    var selected: Bool?
    var edge = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            words(ink, paper, isFilled: false)
                .overlay { words(paper, ink, isFilled: true).mask { Filling(amount: on ? 1 : 0) } }
                .overlay { if edge { Rectangle().strokeBorder(ink, lineWidth: 2) } }
                .animation(.easeOut(duration: 0.3), value: on)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .sensoryFeedback(.selection, trigger: on)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken ?? label)
        .accessibilityAddTraits(selected ?? on ? [.isButton, .isSelected] : .isButton)
    }

    private func words(_ ink: Color, _ paper: Color, isFilled: Bool) -> some View {
        SymbolAndWords(symbol: symbol, words: label, size: size, isFilled: isFilled)
            .padding(.horizontal, 12).frame(maxWidth: wide ? .infinity : nil, minHeight: height - 8)
            .foregroundStyle(ink).background(paper)
    }
}
