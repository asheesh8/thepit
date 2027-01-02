import Foundation

/// Two quiet notes, a second long, then three seconds of nothing.
enum Tone {
    static let ring: Data = {
        let rate = 8000
        let seconds = 4
        var samples = [Int16](repeating: 0, count: rate * seconds)
        for i in 0..<rate {
            let t = Double(i) / Double(rate)
            let edge = min(1, min(t, 1 - t) * 20)
            samples[i] = Int16((sin(2 * .pi * 440 * t) + sin(2 * .pi * 480 * t)) * 2600 * edge)
        }
        func bytes<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
        let size = samples.count * 2
        var wav = Data("RIFF".utf8) + bytes(UInt32(36 + size)) + Data("WAVEfmt ".utf8)
        wav +=
            bytes(UInt32(16)) + bytes(UInt16(1)) + bytes(UInt16(1)) + bytes(UInt32(rate)) + bytes(UInt32(rate * 2))
            + bytes(UInt16(2)) + bytes(UInt16(16))
        wav += Data("data".utf8) + bytes(UInt32(size))
        for sample in samples { wav += bytes(sample) }
        return wav
    }()
}
