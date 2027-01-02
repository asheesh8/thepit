import Foundation

/// Carries pictures of the screen from the iPhone's own screen recorder to the app, through memory both can see.
/// Nothing is kept: each picture replaces an older one, and the last ones are wiped when sharing ends.
final class ScreenPipe {
    enum Word: String { case frame, over, stop }

    private static let slot = 2_000_000, head = 16
    private let memory: UnsafeMutableRawPointer
    private let size = (ScreenPipe.slot + ScreenPipe.head) * 2
    private var count: UInt64 = 0

    /// The group both halves belong to, named after the app. The recorder's own name has one more part.
    static var group: String? {
        guard var id = Bundle.main.bundleIdentifier else { return nil }
        if Bundle.main.bundlePath.hasSuffix(".appex") {
            id = id.split(separator: ".").dropLast().joined(separator: ".")
        }
        return "group." + id
    }
    /// Nil when this build was signed without the group, so screens can't be shared.
    static var file: URL? {
        group.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }?.appending(
            path: "screen"
        )
    }

    /// The recorder takes pictures on a thread of its own, and a late one must not land after the wipe.
    private let turn = NSLock()
    private var closed = false

    init?(_ file: URL) {
        let handle = open(file.path, O_RDWR | O_CREAT, 0o600)
        guard handle >= 0 else { return nil }
        defer { close(handle) }
        guard ftruncate(handle, off_t(size)) == 0,
            let memory = mmap(nil, size, PROT_READ | PROT_WRITE, MAP_SHARED, handle, 0), memory != MAP_FAILED
        else { return nil }
        self.memory = memory
        var file = file
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? file.setResourceValues(values)
    }
    deinit { munmap(memory, size) }

    private func place(_ i: Int) -> UnsafeMutableRawPointer { memory + i * (Self.slot + Self.head) }

    /// Wipes the pictures themselves, not only the count of them. With `closing`, later ones are turned away.
    func clear(closing: Bool = false) {
        turn.withLock {
            closed = closing
            count = 0
            memset(memory, 0, size)
            msync(memory, size, MS_SYNC)
        }
    }

    /// Two places take turns, so one can be read while the other is written.
    func put(_ picture: Data) {
        turn.lock()
        defer { turn.unlock() }
        guard !closed, picture.count <= Self.slot else { return }
        count += 1
        let place = place(Int(count % 2))
        place.storeBytes(of: 0, as: UInt64.self)
        place.storeBytes(of: UInt64(picture.count), toByteOffset: 8, as: UInt64.self)
        picture.withUnsafeBytes { (place + Self.head).copyMemory(from: $0.baseAddress!, byteCount: picture.count) }
        place.storeBytes(of: count, as: UInt64.self)
    }

    /// The newest picture, unless it was being replaced just then.
    func take() -> Data? {
        let marks = (0..<2).map { place($0).load(as: UInt64.self) }
        let i = marks[0] > marks[1] ? 0 : 1
        let mark = marks[i]
        let length = Int(place(i).load(fromByteOffset: 8, as: UInt64.self))
        guard mark > 0, length > 0, length <= Self.slot else { return nil }
        let picture = Data(bytes: place(i) + Self.head, count: length)
        return place(i).load(as: UInt64.self) == mark ? picture : nil
    }

    // MARK: Words between the two halves

    private static func name(_ word: Word) -> CFNotificationName {
        CFNotificationName("\(group ?? "pit").screen.\(word.rawValue)" as CFString)
    }
    static func say(_ word: Word) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), name(word), nil, nil, true)
    }

    /// Calls back for as long as the listener is kept.
    final class Listener {
        private let heard: () -> Void
        init(_ word: Word, _ heard: @escaping () -> Void) {
            self.heard = heard
            CFNotificationCenterAddObserver(
                CFNotificationCenterGetDarwinNotifyCenter(),
                Unmanaged.passUnretained(self).toOpaque(),
                { _, me, _, _, _ in
                    guard let me else { return }
                    let listener = Unmanaged<Listener>.fromOpaque(me).takeUnretainedValue()
                    DispatchQueue.main.async { listener.heard() }
                },
                ScreenPipe.name(word).rawValue,
                nil,
                .deliverImmediately
            )
        }
        deinit {
            CFNotificationCenterRemoveEveryObserver(
                CFNotificationCenterGetDarwinNotifyCenter(),
                Unmanaged.passUnretained(self).toOpaque()
            )
        }
    }
}
