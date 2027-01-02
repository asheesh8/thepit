import Foundation

/// The time the app goes by. Tests can move it, so pictures don't depend on when they are taken.
enum Clock {
    static var shift: TimeInterval = 0
    static var now: Date { Date.now.addingTimeInterval(shift) }

    #if DEBUG
    /// Moves to 10:07 in the morning of the trading day it is now, so a test finds the same page at any hour.
    static func moveToThisMorning() {
        shift = TradingDay(.now).middle.timeIntervalSinceNow - 113 * 60
    }
    #endif
}
