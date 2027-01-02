#if DEBUG
import SwiftUI
import UIKit

/// Made-up calls for pictures and tests. Nobody is on the other end.
extension Samples {
    @MainActor static func pretendCalls(_ pit: Pit, _ arguments: [String]) {
        pit.calls.pretending = true
        pit.calls.silent = arguments.contains("-silent")
        let marcus = Room(id: UUID(), name: "marcus", other: "marcus", photos: ["marcus": PretendPictures.marcus])
        if arguments.contains("-group") {
            let crew = Room(
                id: UUID(),
                name: "NY open crew",
                isGroup: true,
                names: ["kofi": "kofi", "dee": "dee_trades", "marcus": "marcus"],
                photos: ["kofi": PretendPictures.kofi, "dee": PretendPictures.dee, "marcus": PretendPictures.marcus]
            )
            let media = Media(routes: [])
            var call = Calls.Call(room: crew, stage: .talking(since: Clock.now.addingTimeInterval(-760)), mine: true)
            call.sharing = true
            call.loud = true
            if arguments.contains("-camera") {
                media.pretend(desk, mine: true)
                media.pretend(desk, mine: false, by: "kofi")
                call.camera = true
            }
            pit.calls.pretend(call, sound: media, people: ["kofi", "dee", "marcus", "me"])
        }
        if arguments.contains("-ringing") { pit.calls.pretend(.init(room: marcus, stage: .incoming, mine: false)) }
        if arguments.contains("-talking") {
            let media = Media(routes: [])
            var call = Calls.Call(room: marcus, stage: .talking(since: Clock.now.addingTimeInterval(-252)), mine: true)
            if arguments.contains("-chart") { media.pretend(chart, mine: false, screen: true) }
            if arguments.contains("-camera") {
                media.pretend(desk, mine: true)
                call.camera = true
            }
            pit.calls.pretend(call, sound: media)
        }
    }

    private static func draw(_ size: CGSize, _ work: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { work($0.cgContext) }
    }

    /// A chart someone might share: a fall through the Asia low, then back up.
    static var chart: UIImage {
        draw(CGSize(width: 960, height: 1280)) { c in
            UIColor(white: 0.09, alpha: 1).setFill()
            c.fill(CGRect(x: 0, y: 0, width: 960, height: 1280))
            UIColor(white: 1, alpha: 0.5).setFill()
            c.fill(CGRect(x: 0, y: 860, width: 960, height: 3))
            ("Asia low" as NSString).draw(
                at: CGPoint(x: 24, y: 872),
                withAttributes: [.font: UIFont.systemFont(ofSize: 30), .foregroundColor: UIColor(white: 1, alpha: 0.7)]
            )
            let closes: [CGFloat] = [
                420, 380, 440, 500, 470, 560, 610, 590, 680, 740, 720, 800, 930, 980, 860, 760, 700, 720, 610, 540,
            ]
            for (i, close) in closes.enumerated() where i > 0 {
                let open = closes[i - 1]
                let x = CGFloat(i) * 46 + 10
                let up = close < open
                (up
                    ? UIColor(red: 0.25, green: 0.7, blue: 0.6, alpha: 1)
                    : UIColor(red: 0.85, green: 0.3, blue: 0.3, alpha: 1)).setFill()
                c.fill(CGRect(x: x, y: min(open, close), width: 28, height: max(6, abs(open - close))))
                c.fill(CGRect(x: x + 12, y: min(open, close) - 26, width: 4, height: abs(open - close) + 58))
            }
        }
    }

    /// What a camera on a desk might see, without being anyone.
    static var desk: UIImage {
        draw(CGSize(width: 480, height: 640)) { c in
            UIColor(Color.line).setFill()
            c.fill(CGRect(x: 0, y: 0, width: 480, height: 640))
            UIColor(Color.soft).setFill()
            c.fillEllipse(in: CGRect(x: 150, y: 170, width: 180, height: 220))
            c.fillEllipse(in: CGRect(x: 60, y: 400, width: 360, height: 420))
        }
    }
}
#endif
