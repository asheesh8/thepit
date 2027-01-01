import Foundation

/// The time the app goes by. Tests can move it, so pictures don't depend on when they are taken.
enum Clock {
    static var shift: TimeInterval = 0
    static var now: Date { Date.now.addingTimeInterval(shift) }
}
