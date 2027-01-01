import Foundation

/// Hides a saved file the way a restarted iPhone does. It is there, but it can't be read.
/// A folder in its place does that for whoever runs the test.
struct LockedFile {
    let url: URL
    private var hidden: URL { url.appendingPathExtension("hidden") }

    init(_ url: URL) throws {
        self.url = url
        try FileManager.default.moveItem(at: url, to: hidden)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    }

    func unlock() throws {
        try FileManager.default.removeItem(at: url)
        try FileManager.default.moveItem(at: hidden, to: url)
    }
}
