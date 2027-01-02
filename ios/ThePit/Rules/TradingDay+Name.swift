import Foundation

extension TradingDay {
    /// "Friday, January 15", the futures day's own name wherever the trader is.
    var nameAndDate: String {
        let months = [
            "January", "February", "March", "April", "May", "June",
            "July", "August", "September", "October", "November", "December",
        ]
        return "\(name), \(months[month - 1]) \(day)"
    }
}
