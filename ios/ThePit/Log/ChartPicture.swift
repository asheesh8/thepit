import UIKit

/// Shows and shrinks chart pictures. This is apart from `Ledger`, so the journal needs no screen.
extension Ledger {
    func chart(_ trade: UUID) -> UIImage? {
        charts.flatMap { UIImage(contentsOfFile: $0.url(trade).path) }
    }

    /// Keeps a smaller copy of a chart picture. False when it could not be read or written.
    func keep(chart data: Data?, for trade: UUID) -> Bool {
        guard let charts, let data, let image = UIImage(data: data),
            let small = Self.shrink(image).jpegData(compressionQuality: 0.8)
        else { return false }
        do { try charts.save(small, for: trade) } catch { return false }
        change { $0.markChart(on: trade) }
        return true
    }

    private static func shrink(_ image: UIImage) -> UIImage {
        let scale = min(1, 1600 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
