import Foundation

/// Everything the trader wrote, cut into pieces that can travel one at a time. Each piece is plain text in one
/// fixed form, so two phones holding the same thing hold the same text.
struct SyncedItems: Equatable {
    enum Kind: String, Codable, CaseIterable { case account, state, trade, closing, money, week, checkin }

    struct Key: Hashable, Codable {
        var kind: Kind
        var key: String
    }

    /// What only matters today: the walk, a day stopped early, a day opened again.
    struct Today: Codable, Equatable {
        var hold: Hold?
        var doneDay: TradingDay?
        var doneCount: Int?
        var reopened: Closing?
        var taken: LedgerBook.Taken?
    }

    private(set) var items: [Key: String] = [:]

    init(checkIns: [CheckIn]?, book: LedgerBook) {
        for checkIn in checkIns ?? [] { put(checkIn, .checkin, checkIn.day.key) }
        for account in book.accounts { put(account, .account, account.id.key) }
        for trade in book.trades { put(trade, .trade, trade.id.key) }
        for closing in book.closings { put(closing, .closing, closing.day.key) }
        for money in book.money { put(money, .money, money.id.key) }
        for week in book.weeks { put(week, .week, week.week.key) }
        let today = Today(
            hold: book.hold,
            doneDay: book.doneDay,
            doneCount: book.doneCount,
            reopened: book.reopened,
            taken: book.taken
        )
        if today != Today() { put(today, .state, "today") }
    }

    private mutating func put(_ value: some Encodable, _ kind: Kind, _ key: String) {
        items[Key(kind: kind, key: key)] = Self.text(value)
    }

    // MARK: Text

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // Whole milliseconds, so reading a time back and writing it again never changes it.
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(Int64((date.timeIntervalSince1970 * 1000).rounded()))
        }
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom {
            Date(timeIntervalSince1970: Double(try $0.singleValueContainer().decode(Int64.self)) / 1000)
        }
        return decoder
    }()

    static func text(_ value: some Encodable) -> String { String(decoding: try! encoder.encode(value), as: UTF8.self) }
    static func read<T: Decodable>(_ text: String, as type: T.Type = T.self) -> T? {
        try? decoder.decode(T.self, from: Data(text.utf8))
    }

    /// A piece from the server, in this phone's own form. Nil when this version of the app can't read it.
    static func text(_ kind: Kind, from container: KeyedDecodingContainer<Row.CodingKeys>) -> String? {
        func read<T: Codable>(_ type: T.Type) -> String? {
            (try? container.decode(T.self, forKey: .body)).map { text($0) }
        }
        return switch kind {
        case .checkin: read(CheckIn.self)
        case .trade: read(Trade.self)
        case .closing: read(Closing.self)
        case .account: read(PropAccount.self)
        case .money: read(Money.self)
        case .week: read(WeekNote.self)
        case .state: read(Today.self)
        }
    }

    /// One row from the server.
    struct Row: Decodable {
        enum CodingKeys: String, CodingKey { case kind, key, rev, body }
        var key: Key
        var rev: Int
        /// Nil when it was deleted, or when this version of the app can't read it.
        var body: String?
        var unreadable = false

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let kind = try container.decode(Kind.self, forKey: .kind)
            key = Key(kind: kind, key: try container.decode(String.self, forKey: .key))
            rev = try container.decode(Int.self, forKey: .rev)
            if try !container.decodeNil(forKey: .body) {
                body = SyncedItems.text(kind, from: container)
                unreadable = body == nil
            }
        }
    }

    // MARK: Both changed

    /// This phone and another one changed the same thing. Never nil unless both deleted it.
    static func settle(_ kind: Kind, here: String?, there: String?, day: TradingDay) -> String? {
        // Something written beats something deleted.
        guard let here else { return there }
        guard let there else { return here }
        switch kind {
        case .checkin:
            // The morning's promise was made once. Signing again on another phone doesn't loosen it.
            guard let a: CheckIn = read(here), let b: CheckIn = read(there) else { return here }
            return a.signedAt ?? .distantFuture <= b.signedAt ?? .distantFuture ? here : there
        case .closing:
            guard let a: Closing = read(here), let b: Closing = read(there) else { return here }
            return a.signedAt ?? .distantPast >= b.signedAt ?? .distantPast ? here : there
        case .account:
            // The smaller room, so the app never shows more dollars left than either phone did.
            guard let a: PropAccount = read(here), let b: PropAccount = read(there) else { return here }
            guard let roomA = a.room(on: day), let roomB = b.room(on: day), roomA != roomB else {
                return a.typedAt >= b.typedAt ? here : there
            }
            return roomA < roomB ? here : there
        default: return here
        }
    }
}

extension Ledger {
    /// Puts pieces from the account into the book. Nil takes one out.
    func apply(_ pieces: [SyncedItems.Key: String?]) {
        change { book in
            for (piece, text) in pieces {
                func replace<T: Decodable>(_ list: inout [T], _ id: (T) -> String) {
                    let value: T? = text.flatMap { SyncedItems.read($0) }
                    if let i = list.firstIndex(where: { id($0) == piece.key }) {
                        if let value { list[i] = value } else { list.remove(at: i) }
                    } else if let value {
                        list.append(value)
                    }
                }
                switch piece.kind {
                case .account: replace(&book.accounts) { $0.id.key }
                case .trade: replace(&book.trades) { $0.id.key }
                case .closing: replace(&book.closings) { $0.day.key }
                case .money: replace(&book.money) { $0.id.key }
                case .week: replace(&book.weeks) { $0.week.key }
                case .state:
                    let today = text.flatMap { SyncedItems.read($0, as: SyncedItems.Today.self) } ?? SyncedItems.Today()
                    book.hold = today.hold
                    book.doneDay = today.doneDay
                    book.doneCount = today.doneCount
                    book.reopened = today.reopened
                    book.taken = today.taken
                case .checkin: break
                }
            }
            // Losses in a row and the day's lowest point go by the order of the trades.
            if pieces.keys.contains(where: { $0.kind == .trade }) { book.trades.sort { $0.at < $1.at } }
            if pieces.keys.contains(where: { $0.kind == .closing }) { book.closings.sort { $0.day < $1.day } }
        }
    }
}

extension UUID { var key: String { uuidString.lowercased() } }
extension TradingDay { var key: String { String(format: "%04d-%02d-%02d", year, month, day) } }
