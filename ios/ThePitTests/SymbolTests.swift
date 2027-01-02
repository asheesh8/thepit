import SwiftUI
import XCTest

@testable import ThePit

/// A wrong picture name draws nothing, without an error. These tests load every one.
@MainActor
final class SymbolTests: XCTestCase {
    func testEverySymbolLoads() {
        for symbol in Symbol.allCases {
            for picture in [symbol.outline, symbol.filled] {
                XCTAssertNotNil(image(of: picture), "\(symbol) has no picture: \(picture)")
            }
        }
    }

    func testEveryTabChangesWhenItIsOpen() {
        for tab in ThePit.Tab.allCases {
            XCTAssertNotEqual(tab.symbol.outline, tab.symbol.filled, "\(tab) looks the same open and closed")
        }
    }

    func testEveryMarketHasANumberOrADrawing() {
        for family in MarketFamily.allCases {
            if let drawing = family.drawing {
                XCTAssertNotNil(image(of: .ours(drawing)), "\(family) has no drawing")
            } else {
                XCTAssertNotNil(family.number, "\(family) has an empty tile")
            }
        }
    }

    func testMicroAndFullSizeShareATile() {
        XCTAssertEqual(MarketFamily(market: "MNQ"), .nasdaq)
        XCTAssertEqual(MarketFamily(market: "NQ"), .nasdaq)
        XCTAssertEqual(MarketFamily(market: " mcl "), .oil)
        XCTAssertNil(MarketFamily(market: "ZB"))
        XCTAssertNil(MarketFamily(market: ""))
    }

    func testAnAccountTileSaysItsSize() {
        XCTAssertEqual(AccountTile.shortSize(50_000), "50K")
        XCTAssertEqual(AccountTile.shortSize(150_000), "150K")
        XCTAssertEqual(AccountTile.shortSize(500), "500")
    }

    /// For a person to look at: every tile, every symbol, and the rows and buttons that hold them.
    func testPictures() throws {
        for scheme in [ColorScheme.light, .dark] {
            let page = SymbolSheet().frame(width: 375).background(Color.ground).environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: page)
            renderer.scale = 2
            let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
            attachment.name = scheme == .light ? "Y1-symbols-day" : "Y2-symbols-night"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    func testMarketsAndAccountsHaveReadableNames() {
        XCTAssertEqual(MarketFamily.fullName(of: "MNQ"), "Micro Nasdaq")
        XCTAssertEqual(MarketFamily.fullName(of: "gc"), "Gold")
        XCTAssertNil(MarketFamily.fullName(of: "ZB"))

        let combine = PropAccount(name: "Topstep 50K Combine", start: 50_000, maxLoss: 2_000, rule: .fixed)
        XCTAssertEqual(combine.nameBesideSize, "Topstep Combine")
        XCTAssertEqual(PropAccount(name: "50K", start: 50_000, maxLoss: 2_000, rule: .fixed).nameBesideSize, "50K")
    }

    private func image(of picture: Symbol.Picture) -> UIImage? {
        switch picture {
        case .apple(let name): UIImage(systemName: name)
        case .ours(let name): UIImage(named: name)
        }
    }
}

private struct SymbolSheet: View {
    private let markets = ["MNQ", "MES", "MYM", "M2K", "MGC", "SIL", "MCL", "MNG", "ZB"]

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 4) { ForEach(markets, id: \.self) { MarketTile(market: $0) } }
            HStack(spacing: 8) { ForEach(["25K", "50K", "150K"], id: \.self) { AccountTile(label: $0) } }
            LazyVGrid(columns: Array(repeating: GridItem(), count: 8), spacing: 12) {
                ForEach(Symbol.allCases, id: \.self) { SymbolPicture(symbol: $0) }
                ForEach(ThePit.Tab.allCases, id: \.self) { SymbolPicture(symbol: $0.symbol, isFilled: true) }
                SymbolPicture(symbol: .props, isFilled: true)
            }
            Block {
                BlockRow(name: "Extra check-in question", symbol: .habit, value: "Gym") {}
                Hair()
                BlockRow(name: "Ask Pit Boss", symbol: .pitBoss) {}
                Hair()
                BlockRow(name: "Call 988", endSymbol: .call) {}
            }
            HStack(spacing: 8) {
                PanelButton(label: "Ask Pit Boss", symbol: .pitBoss) {}
                PanelButton(label: "Share it", symbol: .share, filled: false) {}
            }
            .padding(.horizontal, 12)
        }
        .foregroundStyle(Color.ink)
        .padding(.vertical, 12)
    }
}
