import SwiftUI
import XCTest
@testable import ThePit

/// Pictures of the session clock and the strip at hours the screen tests don't stop at, for a person to look at.
/// They check nothing by themselves.
final class MarketPictures: XCTestCase {
    private static let moments = [
        (name: "friday", at: "2027-01-15T15:07:00Z"),
        (name: "evening", at: "2027-01-15T01:00:00Z"),
        (name: "weekend", at: "2027-01-16T17:00:00Z"),
        (name: "holiday", at: "2027-01-18T15:07:00Z"),
        (name: "early-close", at: "2027-11-26T15:07:00Z"),
        (name: "summer", at: "2027-07-14T16:40:00Z"),
    ]

    @MainActor func testStripOnASmallIPhone() throws {
        try takePicture("91m-strips-small", of: strips, width: 375, scheme: .light)
    }

    @MainActor func testStripAtNight() throws {
        try takePicture("91m-strips-night", of: strips, width: 402, scheme: .dark)
    }

    @MainActor func testClock() throws {
        for moment in Self.moments {
            let clock = Block { SessionClock(market: market(moment.at)) }
            try takePicture("92m-clock-\(moment.name)", of: clock, width: 375, scheme: .light)
        }
    }

    /// India's hours are half an hour off, so its labels are the widest.
    @MainActor func testClockWithWideLabelsAtNight() throws {
        let clock = Block { SessionClock(market: market(Self.moments[0].at, zone: "Asia/Kolkata")) }
        try takePicture("93m-clock-india", of: clock, width: 375, scheme: .dark)
    }

    @MainActor private var strips: some View {
        VStack(spacing: 12) {
            ForEach(Self.moments.map(\.at), id: \.self) { moment in
                Block {
                    SessionStrip(market: self.market(moment))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                }
            }
        }
    }

    private func market(_ moment: String, zone: String = "America/New_York") -> Market {
        let now = ISO8601DateFormatter().date(from: moment)!
        return Market(day: TradingDay(now), now: now, zone: TimeZone(identifier: zone)!)
    }

    @MainActor private func takePicture(
        _ name: String,
        of content: some View,
        width: CGFloat,
        scheme: ColorScheme
    ) throws {
        let page = content
            .padding(.vertical, 12)
            .frame(width: width)
            .background(Color.ground)
            .environment(\.colorScheme, scheme)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 2

        let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
