import SwiftUI
import UIKit

extension Color {
    init(hex: String, alpha: Double = 1.0) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r, g, b: Double
        var a = alpha
        switch cleaned.count {
        case 3:
            r = Double((value >> 8) * 17) / 255.0
            g = Double(((value >> 4) & 0xF) * 17) / 255.0
            b = Double((value & 0xF) * 17) / 255.0
        case 6:
            r = Double((value >> 16) & 0xFF) / 255.0
            g = Double((value >> 8) & 0xFF) / 255.0
            b = Double(value & 0xFF) / 255.0
        case 8:
            r = Double((value >> 24) & 0xFF) / 255.0
            g = Double((value >> 16) & 0xFF) / 255.0
            b = Double((value >> 8) & 0xFF) / 255.0
            a = alpha * (Double(value & 0xFF) / 255.0)
        default:
            r = 0.92; g = 0.35; b = 0.24
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    var hexString: String {
        let ui = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        guard ui.getRed(&r, green: &g, blue: &b, alpha: &a) else {
            return "#EA583C"
        }
        return String(format: "#%02X%02X%02X", Int(round(r * 255)), Int(round(g * 255)), Int(round(b * 255)))
    }
}

extension UIColor {
    convenience init(hex: String, alpha: CGFloat = 1.0) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r, g, b: CGFloat
        var a = alpha
        switch cleaned.count {
        case 3:
            r = CGFloat((value >> 8) * 17) / 255.0
            g = CGFloat(((value >> 4) & 0xF) * 17) / 255.0
            b = CGFloat((value & 0xF) * 17) / 255.0
        case 6:
            r = CGFloat((value >> 16) & 0xFF) / 255.0
            g = CGFloat((value >> 8) & 0xFF) / 255.0
            b = CGFloat(value & 0xFF) / 255.0
        case 8:
            r = CGFloat((value >> 24) & 0xFF) / 255.0
            g = CGFloat((value >> 16) & 0xFF) / 255.0
            b = CGFloat((value >> 8) & 0xFF) / 255.0
            a = alpha * (CGFloat(value & 0xFF) / 255.0)
        default:
            r = 0.92; g = 0.35; b = 0.24
        }
        self.init(red: r, green: g, blue: b, alpha: a)
    }
}

enum ImageAttachmentProcessor {
    /// Downscales large reference screenshots to max 1024px JPEG so AI vision requests stay fast and compact.
    static func compressForVision(_ data: Data, maxDimension: CGFloat = 1024) -> Data {
        guard let img = UIImage(data: data) else { return data }
        let size = img.size
        let maxSide = max(size.width, size.height)
        guard maxSide > maxDimension else {
            return img.jpegData(compressionQuality: 0.78) ?? data
        }
        let scale = maxDimension / maxSide
        let target = CGSize(width: round(size.width * scale), height: round(size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: target)
        let resized = renderer.image { _ in
            img.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.78) ?? data
    }
}
