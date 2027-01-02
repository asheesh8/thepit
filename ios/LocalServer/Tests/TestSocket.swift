import Foundation

@testable import ThePit

#if canImport(Glibc)
import Glibc
#endif

/// A plain web socket, because Foundation on Linux doesn't come with one. Only for tests on this machine: no
/// encryption.
final class TestSocket: @unchecked Sendable {
    nonisolated(unsafe) private static var all: [TestSocket] = []
    private static let lock = NSLock()
    private let fd: Int32
    private let reading = DispatchQueue(label: "reading"), writing = DispatchQueue(label: "writing")
    private var closed = false

    /// Pulls the plug on every line at once.
    static func cut() {
        lock.withLock {
            all.forEach { $0.close() }
            all = []
        }
    }

    static func dial(_ url: URL) async throws -> Live.Socket {
        let socket = try TestSocket(url)
        lock.withLock { all.append(socket) }
        return Live.Socket(
            send: { text in try await socket.on(socket.writing) { try socket.write(1, Data(text.utf8)) } },
            next: { try await socket.on(socket.reading) { try socket.read() } },
            close: { socket.close() }
        )
    }

    private init(_ url: URL) throws {
        fd = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        var to = sockaddr_in()
        to.sin_family = sa_family_t(AF_INET)
        to.sin_port = UInt16(url.port ?? 80).bigEndian
        to.sin_addr.s_addr = inet_addr("127.0.0.1")
        guard
            withUnsafePointer(
                to: &to,
                {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            ) == 0
        else { throw URLError(.cannotConnectToHost) }
        try push(
            Data(
                "GET \(url.path)?\(url.query ?? "") HTTP/1.1\r\nHost: localhost\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n"
                    .utf8
            )
        )
        var head = Data()
        while !head.suffix(4).elementsEqual(Data("\r\n\r\n".utf8)) { head += try pull(1) }
        guard String(decoding: head, as: UTF8.self).contains(" 101 ") else { throw URLError(.badServerResponse) }
    }

    private func on<T: Sendable>(_ queue: DispatchQueue, _ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { next in queue.async { next.resume(with: Result { try work() }) } }
    }

    func close() {
        if !closed {
            closed = true
            shutdown(fd, Int32(SHUT_RDWR))
        }
    }

    private func push(_ data: Data) throws {
        var rest = data
        while !rest.isEmpty {
            let n = rest.withUnsafeBytes { send(fd, $0.baseAddress!, rest.count, Int32(MSG_NOSIGNAL)) }
            guard n > 0 else { throw URLError(.networkConnectionLost) }
            rest = Data(rest.dropFirst(n))
        }
    }

    private func pull(_ count: Int) throws -> Data {
        var all = Data()
        while all.count < count {
            var part = [UInt8](repeating: 0, count: count - all.count)
            let n = recv(fd, &part, part.count, 0)
            guard n > 0 else { throw URLError(.networkConnectionLost) }
            all += part.prefix(n)
        }
        return all
    }

    private func write(_ kind: UInt8, _ body: Data) throws {
        var frame = Data([0x80 | kind])
        if body.count < 126 {
            frame.append(0x80 | UInt8(body.count))
        } else if body.count < 65536 {
            frame.append(0x80 | 126)
            frame += [UInt8(body.count >> 8), UInt8(body.count & 255)]
        } else {
            frame.append(0x80 | 127)
            frame += (0..<8).reversed().map { UInt8(body.count >> ($0 * 8) & 255) }
        }
        // A mask of zeros leaves the words as they are.
        try push(frame + [0, 0, 0, 0] + body)
    }

    private func read() throws -> String {
        var text = Data()
        while true {
            let head = try pull(2)
            var size = Int(head[1] & 127)
            if size == 126 {
                size = try pull(2).reduce(0) { $0 << 8 | Int($1) }
            } else if size == 127 {
                size = try pull(8).reduce(0) { $0 << 8 | Int($1) }
            }
            let body = size > 0 ? try pull(size) : Data()
            switch head[0] & 15 {
            case 8: throw URLError(.networkConnectionLost)
            case 9: writing.async { try? self.write(10, body) }
            case 10: break
            default:
                text += body
                if head[0] & 128 != 0 { return String(decoding: text, as: UTF8.self) }
            }
        }
    }
}
