import UIKit
import ScritaCore

enum DrawContextRenderer {
    static func render(canvas: DrawCanvasPayload, isDark: Bool, scale: CGFloat = 3.0) -> UIImage {
        let size = CGSize(width: max(1, canvas.width), height: max(1, canvas.height))
        let format = UIGraphicsImageRendererFormat()
        format.opaque = canvas.opaque
        format.scale = scale

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { rendererCtx in
            let ctx = rendererCtx.cgContext
            var fillColor = UIColor.white
            var strokeColor = UIColor.white
            var lineWidth: CGFloat = 1.0

            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)

            for cmd in canvas.commands {
                switch cmd.op {
                case "setFillColor":
                    if let c = cmd.color {
                        fillColor = UIColor(hex: c.hex(isDark: isDark), alpha: c.alpha)
                    }
                case "setStrokeColor":
                    if let c = cmd.color {
                        strokeColor = UIColor(hex: c.hex(isDark: isDark), alpha: c.alpha)
                    }
                case "setLineWidth":
                    if let w = cmd.lineWidth { lineWidth = CGFloat(w) }
                case "fillRect":
                    if let r = cmd.rect {
                        let color = cmd.color.map { UIColor(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? fillColor
                        ctx.setFillColor(color.cgColor)
                        ctx.fill(CGRect(x: r.x, y: r.y, width: r.width, height: r.height))
                    }
                case "strokeRect":
                    if let r = cmd.rect {
                        let color = cmd.color.map { UIColor(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? strokeColor
                        ctx.setStrokeColor(color.cgColor)
                        ctx.setLineWidth(CGFloat(cmd.lineWidth ?? Double(lineWidth)))
                        ctx.stroke(CGRect(x: r.x, y: r.y, width: r.width, height: r.height))
                    }
                case "fillEllipse":
                    if let r = cmd.rect {
                        let color = cmd.color.map { UIColor(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? fillColor
                        ctx.setFillColor(color.cgColor)
                        ctx.fillEllipse(in: CGRect(x: r.x, y: r.y, width: r.width, height: r.height))
                    }
                case "strokeEllipse":
                    if let r = cmd.rect {
                        let color = cmd.color.map { UIColor(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? strokeColor
                        ctx.setStrokeColor(color.cgColor)
                        ctx.setLineWidth(CGFloat(cmd.lineWidth ?? Double(lineWidth)))
                        ctx.strokeEllipse(in: CGRect(x: r.x, y: r.y, width: r.width, height: r.height))
                    }
                case "strokePath":
                    guard let pts = cmd.points, !pts.isEmpty else { continue }
                    let path = buildCGPath(from: pts)
                    let color = cmd.color.map { UIColor(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? strokeColor
                    ctx.addPath(path)
                    ctx.setStrokeColor(color.cgColor)
                    ctx.setLineWidth(CGFloat(cmd.lineWidth ?? Double(lineWidth)))
                    ctx.setLineCap(.round)
                    ctx.setLineJoin(.round)
                    ctx.strokePath()
                case "fillPath":
                    guard let pts = cmd.points, !pts.isEmpty else { continue }
                    let path = buildCGPath(from: pts)
                    let color = cmd.color.map { UIColor(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? fillColor
                    ctx.addPath(path)
                    ctx.setFillColor(color.cgColor)
                    ctx.fillPath()
                case "drawText":
                    if let text = cmd.text, let pt = cmd.point {
                        let color = cmd.color.map { UIColor(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? fillColor
                        let attrs: [NSAttributedString.Key: Any] = [
                            .font: uiFont(from: cmd.font),
                            .foregroundColor: color
                        ]
                        (text as NSString).draw(at: CGPoint(x: pt.x, y: pt.y), withAttributes: attrs)
                    }
                case "drawTextInRect":
                    if let text = cmd.text, let r = cmd.rect {
                        let color = cmd.color.map { UIColor(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? fillColor
                        let style = NSMutableParagraphStyle()
                        switch cmd.alignment {
                        case "center": style.alignment = .center
                        case "right": style.alignment = .right
                        default: style.alignment = .left
                        }
                        let attrs: [NSAttributedString.Key: Any] = [
                            .font: uiFont(from: cmd.font),
                            .foregroundColor: color,
                            .paragraphStyle: style
                        ]
                        (text as NSString).draw(in: CGRect(x: r.x, y: r.y, width: r.width, height: r.height), withAttributes: attrs)
                    }
                case "drawImage":
                    guard let r = cmd.rect else { continue }
                    let targetRect = CGRect(x: r.x, y: r.y, width: r.width, height: r.height)
                    if let symbolName = cmd.sfSymbolName,
                       let base = UIImage(systemName: symbolName) {
                        let tint = cmd.color.map { UIColor(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? fillColor
                        let tinted = base.withTintColor(tint, renderingMode: .alwaysOriginal)
                        tinted.draw(in: targetRect)
                    } else if let b64 = cmd.remoteDataBase64,
                              let data = Data(base64Encoded: b64),
                              let img = UIImage(data: data) {
                        img.draw(in: targetRect)
                    }
                default:
                    continue
                }
            }
        }
    }

    private static func buildCGPath(from points: [DrawPathPoint]) -> CGPath {
        let path = CGMutablePath()
        for p in points {
            switch p.op {
            case "move":
                path.move(to: CGPoint(x: p.x, y: p.y))
            case "line":
                path.addLine(to: CGPoint(x: p.x, y: p.y))
            case "close":
                path.closeSubpath()
            default:
                continue
            }
        }
        return path
    }

    private static func uiFont(from value: WidgetFontValue?) -> UIFont {
        guard let value else { return .systemFont(ofSize: 14) }
        let size = CGFloat(value.size)
        let weight: UIFont.Weight
        switch value.weight {
        case "ultraLight": weight = .ultraLight
        case "thin": weight = .thin
        case "light": weight = .light
        case "medium": weight = .medium
        case "semibold": weight = .semibold
        case "bold": weight = .bold
        case "heavy": weight = .heavy
        case "black": weight = .black
        default: weight = .regular
        }
        if value.design == "monospaced" {
            return .monospacedSystemFont(ofSize: size, weight: weight)
        }
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        if value.design == "rounded", let desc = base.fontDescriptor.withDesign(.rounded) {
            return UIFont(descriptor: desc, size: size)
        }
        return base
    }
}
