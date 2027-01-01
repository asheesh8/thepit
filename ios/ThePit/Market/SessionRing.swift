import SwiftUI

/// Where things go on the session clock. It turns a place in the day and a distance from the middle into a point,
/// and a tap back into a session.
///
/// Distances are written for a ring of 140 points, and shrink together on a narrow iPhone.
struct SessionRing {
    static let labelDistance: CGFloat = 146
    static let labelSize: CGFloat = 13

    let center: CGPoint
    let shrink: CGFloat

    init(size: CGSize, hourLabels: [String]) {
        center = CGPoint(x: size.width / 2, y: size.height / 2)
        // The hours at the left and right need room between the ring and the block's edge.
        let roomForRing = size.width / 2 - Self.widest(hourLabels) - 8
        shrink = max(0, min(1, roomForRing / Self.labelDistance))
    }

    private static func widest(_ labels: [String]) -> CGFloat {
        let font = UIFont(name: PitFont.medium, size: labelSize) ?? .systemFont(ofSize: labelSize)
        return labels.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
    }

    /// London and New York overlap, so New York runs inside.
    static func distance(of session: Session) -> CGFloat {
        session == .newYork ? 103 : 117
    }

    func angle(_ position: Double) -> Angle {
        .degrees(position * 360 - 90)
    }

    func point(_ position: Double, distance: CGFloat) -> CGPoint {
        let radians = angle(position).radians
        let reach = distance * shrink
        return CGPoint(x: center.x + CGFloat(cos(radians)) * reach, y: center.y + CGFloat(sin(radians)) * reach)
    }

    func spoke(_ position: Double, from inner: CGFloat, to outer: CGFloat) -> Path {
        var path = Path()
        path.move(to: point(position, distance: inner))
        path.addLine(to: point(position, distance: outer))
        return path
    }

    /// The session whose arc is under a tap, or nil beside the arcs. The arcs are thin, so the area around them counts.
    func session(at tap: CGPoint, on scale: FuturesDayScale) -> Session? {
        guard shrink > 0 else { return nil }
        let fromCenter = CGSize(width: tap.x - center.x, height: tap.y - center.y)
        let distance = hypot(fromCenter.width, fromCenter.height) / shrink
        guard (80...150).contains(distance) else { return nil }

        // A quarter turn, because the day starts at the top and angles start at the right.
        let turns = atan2(Double(fromCenter.height), Double(fromCenter.width)) / (2 * .pi) + 0.25
        let position = turns < 0 ? turns + 1 : turns
        let halfwayBetweenArcs: CGFloat = 110
        return scale.session(at: position, preferred: distance < halfwayBetweenArcs ? .newYork : .london)
    }
}
