import Foundation

/// The chart pictures of trades. Each is a file named after its trade, in a folder next to the journal.
struct ChartFiles {
    private let folder: URL

    init(beside journal: URL) {
        folder = journal.deletingLastPathComponent().appending(path: "ledger-charts")
    }

    func url(_ trade: UUID) -> URL { folder.appending(path: "\(trade.uuidString).jpg") }

    func save(_ picture: Data, for trade: UUID) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try picture.write(to: url(trade), options: .atomic)
    }

    /// Most trades have no picture, and then there is nothing to delete.
    func remove(_ trade: UUID) { try? FileManager.default.removeItem(at: url(trade)) }
    func removeAll() { try? FileManager.default.removeItem(at: folder) }
}
