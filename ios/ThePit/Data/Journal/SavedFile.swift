import Foundation

/// One of the app's own files on this iPhone, and the only way the app reads or writes them.
///
/// "Nothing there" and "couldn't open it" are different answers. An iPhone that restarted keeps files locked until
/// it is unlocked once, and a call can start the app before that. A store that took a locked file for an empty one
/// would later save its emptiness over the real one, so this refuses to write what it could not open.
final class SavedFile {
    enum Problem: Error {
        case locked
    }

    let url: URL
    /// The file is there but couldn't be opened the last time it was read.
    private(set) var isLocked = false

    init(_ url: URL) {
        self.url = url
    }

    /// Nil if there is no file, or if it is locked. Ask `isLocked` before taking nil for a first launch.
    func read() -> Data? {
        do {
            let data = try Data(contentsOf: url)
            isLocked = false
            return data
        } catch CocoaError.fileReadNoSuchFile {
            isLocked = false
            return nil
        } catch {
            isLocked = true
            return nil
        }
    }

    /// All of it or nothing, and locked until the iPhone was unlocked once. Linux runs the tests and has no such lock.
    #if os(Linux)
    private static let safely: Data.WritingOptions = .atomic
    #else
    private static let safely: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    #endif

    func write(_ data: Data) throws {
        guard !isLocked else { throw Problem.locked }
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: url, options: Self.safely)
    }

    /// Keeps a copy of a file this version can open but not understand, before something new is saved in its place.
    func setAside(at date: Date = .now) {
        let name = url.deletingPathExtension()
        let copy = name.appendingPathExtension("unread-\(Int(date.timeIntervalSince1970)).json")
        try? FileManager.default.copyItem(at: url, to: copy)
    }

    /// Keeps the file exactly as it was when this build first opened it, so an update that goes wrong can be put right.
    func keepCopy(before build: String) {
        let copy = url.deletingPathExtension().appendingPathExtension("before-\(build).json")
        guard !FileManager.default.fileExists(atPath: copy.path) else { return }
        // The app works without the copy, and the next launch tries again.
        try? FileManager.default.copyItem(at: url, to: copy)
    }

    /// Deletes the file and every copy kept of it, because the trader asked for it. Folders next to it, such as the
    /// ledger's charts, belong to the store that made them.
    func erase() {
        let folder = url.deletingLastPathComponent()
        let stem = url.deletingPathExtension().lastPathComponent
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names where name.hasPrefix("\(stem).") {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
        isLocked = false
    }
}
