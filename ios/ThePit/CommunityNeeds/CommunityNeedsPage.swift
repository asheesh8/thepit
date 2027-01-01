import SwiftUI

/// Community Needs: what traders asked the app to do, and what became of it.
struct CommunityNeedsPage: View {
    @Environment(Pit.self) private var pit

    private var needs: CommunityNeeds { pit.floor.communityNeeds }

    var body: some View {
        VStack(spacing: 0) {
            top
            ScrollView {
                if let requests = needs.requestsInSection {
                    list(requests)
                }
            }
            .refreshable { await load() }
            .background(Color.ground)
            .modifier(Settles())
            FloorTray {
                BottomAction(label: "Ask for something") { pit.floor.open(.askForFeature) }
                Color.panelLine.frame(height: 1)
            }
        }
        // Again each time the trader comes back to this page, because they may have changed something.
        .task(id: pit.floor.path.last?.page) {
            if pit.floor.path.last?.page == .communityNeeds { await load() }
        }
    }

    private var top: some View {
        VStack(spacing: 0) {
            BackBar(to: "Settings", back: { pit.closeCommunityNeeds() }) { EmptyView() }
            TitleBar(title: "Community Needs") { EmptyView() }
            SectionPicker()
            Hair()
        }
        .modifier(Settles(by: 0))
    }

    @ViewBuilder private func list(_ requests: [FeatureRequest]) -> some View {
        if requests.isEmpty {
            Words(nothingHere, size: 40)
                .padding(.leading, 24).padding(.trailing, 20).padding(.top, 16)
        }
        LazyVStack(spacing: 12) {
            ForEach(requests) { FeatureRequestRow(request: $0) }
        }
        .padding(.vertical, 12)
        .id(needs.section)
        .transition(.opacity)
    }

    private var nothingHere: [Phrase] {
        switch needs.section {
        case .wanted: [.app("Nobody has asked for"), .mine("anything yet.")]
        case .built: [.app("Nothing here is"), .mine("built yet.")]
        case .notNow: [.app("Nothing was"), .mine("turned down.")]
        }
    }

    private func load() async {
        await pit.floor.attempt { try await needs.load() }
    }
}

/// Wanted, Built and Not now, with a line under the one that is open.
private struct SectionPicker: View {
    @Environment(Pit.self) private var pit
    @Namespace private var line

    var body: some View {
        HStack(spacing: 22) {
            ForEach(CommunityNeeds.Section.allCases, id: \.self) { section in
                button(section)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24).padding(.bottom, 4)
    }

    private func button(_ section: CommunityNeeds.Section) -> some View {
        let needs = pit.floor.communityNeeds
        let isOpen = needs.section == section
        return Button {
            withAnimation(.settle) { needs.section = section }
        } label: {
            Text(section.rawValue)
                .font(isOpen ? .pitBold(20) : .custom(PitFont.regular, fixedSize: 20))
                .tracking(-0.3)
                .lineLimit(1).minimumScaleFactor(0.7)
                .overlay(alignment: .bottom) {
                    if isOpen { underline }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .foregroundStyle(isOpen ? Color.ink : Color.soft)
        .buttonStyle(Pressed())
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }

    private var underline: some View {
        Color.mark
            .frame(height: 3)
            .offset(y: 3)
            .matchedGeometryEffect(id: "line", in: line)
    }
}
