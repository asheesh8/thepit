import Foundation

/// What is on the phone where the app keeps one of its files.
///
/// "Nothing there" and "couldn't open it" are different answers. An iPhone that restarted keeps files locked until
/// it is unlocked once, and a call can start the app before that. Treating a locked file as an empty one
/// would save an empty book over the real one.
enum SavedFile {
    case missing
    case locked
    case found(Data)

    static func read(_ url: URL) -> SavedFile {
        do {
            return .found(try Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            return .missing
        } catch {
            return .locked
        }
    }
}
