import SwiftUI
import UIKit
import ScritaCore

struct ScriptableStageView: View {
    let output: ExecutedWidgetOutput?
    let family: WidgetFamily
    let wallpaper: WidgetWallpaper
    let finish: WidgetFinish
    let isRunning: Bool
    var onTapURL: ((String) -> Void)? = nil
    @Environment(\.colorScheme) private var colorScheme

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        ZStack {
            Self.wallpaperView(for: wallpaper)
            Group {
                if let widget = output?.result.widget {
                    RenderedWidgetCard(
                        widget: widget,
                        canvasImages: output?.canvasImages ?? [:],
                        family: family,
                        finish: finish,
                        isDark: isDark,
                        onTapURL: onTapURL
                    )
                    .scaleEffect(scaleFactor(for: family))
                } else {
                    ProgressView()
                        .tint(wallpaper == .minimal ? .secondary : .white)
                }
            }
            .opacity(isRunning ? 0.65 : 1.0)
            .animation(.easeInOut(duration: 0.2), value: isRunning)
        }
        .frame(maxWidth: .infinity)
        .frame(height: stageHeight)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(wallpaper == .minimal ? .black.opacity(0.08) : .white.opacity(0.16), lineWidth: 0.75)
        )
    }

    private var stageHeight: CGFloat {
        switch family {
        case .large: return 226
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: return 138
        case .small, .medium: return 188
        }
    }

    private func scaleFactor(for family: WidgetFamily) -> CGFloat {
        switch family {
        case .small: return 0.94
        case .medium: return 0.92
        case .large: return 0.57
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: return 1.15
        }
    }

    static func wallpaperView(for wallpaper: WidgetWallpaper) -> some View {
        let colors: [Color]
        let glowColor: Color
        switch wallpaper {
        case .sunset:
            colors = [Color(hex: "#581C87"), Color(hex: "#9A3412"), Color(hex: "#1E1B4B")]
            glowColor = Color(hex: "#FB923C").opacity(0.28)
        case .aurora:
            colors = [Color(hex: "#020617"), Color(hex: "#0F172A"), Color(hex: "#064E3B")]
            glowColor = Color(hex: "#34D399").opacity(0.24)
        case .indigo:
            colors = [Color(hex: "#1E1B4B"), Color(hex: "#312E81"), Color(hex: "#0F172A")]
            glowColor = Color(hex: "#818CF8").opacity(0.30)
        case .ocean:
            colors = [Color(hex: "#0C4A6E"), Color(hex: "#0369A1"), Color(hex: "#082F49")]
            glowColor = Color(hex: "#38BDF8").opacity(0.28)
        case .obsidian:
            colors = [Color(hex: "#090D16"), Color(hex: "#18181B"), Color(hex: "#27272A")]
            glowColor = Color(hex: "#A1A1AA").opacity(0.18)
        case .minimal:
            colors = [Color(hex: "#E2E8F0"), Color(hex: "#F1F5F9"), Color(hex: "#CBD5E1")]
            glowColor = Color.white.opacity(0.45)
        }
        return ZStack {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(
                colors: [glowColor, .clear],
                center: .topTrailing,
                startRadius: 12,
                endRadius: 240
            )
        }
    }
}

struct RenderedWidgetCard: View {
    let widget: RenderedWidget
    let canvasImages: [String: UIImage]
    let family: WidgetFamily
    let finish: WidgetFinish
    let isDark: Bool
    var onTapURL: ((String) -> Void)? = nil

    private var targetSize: CGSize {
        let s = family.previewSize
        return CGSize(width: s.width, height: s.height)
    }

    private var cornerRadius: CGFloat {
        switch family {
        case .accessoryCircular: return targetSize.height / 2
        case .accessoryRectangular, .accessoryInline: return 16
        case .small, .medium, .large: return 22
        }
    }

    var body: some View {
        let card = VStack(alignment: .leading, spacing: widget.spacing) {
            ForEach(Array(widget.children.enumerated()), id: \.offset) { _, element in
                renderElement(element)
            }
        }
        .padding(EdgeInsets(
            top: widget.padding.top,
            leading: widget.padding.leading,
            bottom: widget.padding.bottom,
            trailing: widget.padding.trailing
        ))
        .frame(width: targetSize.width, height: targetSize.height, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(finish == .clear ? 0.42 : 0.16), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(family.isLockScreen ? 0.12 : 0.28), radius: 14, y: 6)
        .saturation(finish == .tinted ? 0.42 : 1.0)

        if let url = widget.url, url.contains("?"), let onTapURL {
            card.contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .onTapGesture { onTapURL(url) }
        } else {
            card
        }
    }

    private func makeGradient(_ grad: WidgetGradientValue) -> LinearGradient {
        let start = UnitPoint(x: grad.startPoint.x, y: grad.startPoint.y)
        let end = UnitPoint(x: grad.endPoint.x, y: grad.endPoint.y)
        if grad.locations.count == grad.colors.count && !grad.colors.isEmpty {
            let stops = zip(grad.colors, grad.locations).map { pair in
                Gradient.Stop(
                    color: Color(hex: pair.0.hex(isDark: isDark), alpha: pair.0.alpha),
                    location: CGFloat(max(0, min(1, pair.1)))
                )
            }
            return LinearGradient(stops: stops, startPoint: start, endPoint: end)
        }
        return LinearGradient(
            colors: grad.colors.map { Color(hex: $0.hex(isDark: isDark), alpha: $0.alpha) },
            startPoint: start,
            endPoint: end
        )
    }

    @ViewBuilder
    private var cardBackground: some View {
        if finish == .clear || family.isLockScreen {
            Color.white.opacity(finish == .clear ? 0.18 : 0.16)
                .background(.ultraThinMaterial)
        } else if let bgImg = widget.backgroundImage {
            renderBackgroundImage(bgImg)
        } else if let grad = widget.backgroundGradient, !grad.colors.isEmpty {
            makeGradient(grad)
        } else if let bg = widget.backgroundColor {
            Color(hex: bg.hex(isDark: isDark), alpha: bg.alpha)
        } else {
            Color(hex: "#141826")
        }
    }

    @ViewBuilder
    private func renderBackgroundImage(_ node: WidgetImageNode) -> some View {
        if let cid = node.canvasId, let ui = canvasImages[cid] {
            Image(uiImage: ui)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else if let b64 = node.remoteDataBase64,
                  let data = Data(base64Encoded: b64),
                  let ui = UIImage(data: data) {
            Image(uiImage: ui)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            Color(hex: "#141826")
        }
    }

    private func renderElement(_ element: WidgetElement, inHorizontalStack: Bool = false) -> AnyView {
        switch element {
        case .spacer(let spacer):
            if let len = spacer.length {
                if inHorizontalStack {
                    return AnyView(Spacer(minLength: CGFloat(len)).frame(width: CGFloat(len)))
                }
                return AnyView(Spacer(minLength: CGFloat(len)).frame(height: CGFloat(len)))
            }
            return AnyView(Spacer(minLength: 0))

        case .text(let node):
            let color = node.textColor.map { Color(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? .white
            let textAlign: TextAlignment = {
                switch node.alignment {
                case "center": return .center
                case "trailing": return .trailing
                default: return .leading
                }
            }()
            let shadowColor = node.shadowColor.map { Color(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? .clear
            let baseText = Text(node.text)
                .font(swiftUIFont(node.font))
                .foregroundStyle(color.opacity(node.textOpacity))
                .multilineTextAlignment(textAlign)
                .lineLimit(node.lineLimit)
                .minimumScaleFactor(CGFloat(node.minimumScaleFactor))
                .shadow(
                    color: node.shadowRadius > 0 ? shadowColor : .clear,
                    radius: CGFloat(node.shadowRadius),
                    x: CGFloat(node.shadowOffset.x),
                    y: CGFloat(node.shadowOffset.y)
                )
            if inHorizontalStack {
                return AnyView(baseText)
            }
            return AnyView(baseText.frame(maxWidth: .infinity, alignment: frameAlignment(node.alignment)))

        case .date(let node):
            let date = Date(timeIntervalSince1970: node.timestampMs / 1000.0)
            let color = node.textColor.map { Color(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? .white
            let baseDate = Text(date, style: dateStyle(node.style))
                .font(swiftUIFont(node.font))
                .foregroundStyle(color.opacity(node.textOpacity))
            if inHorizontalStack {
                return AnyView(baseDate)
            }
            return AnyView(baseDate.frame(maxWidth: .infinity, alignment: frameAlignment(node.alignment)))

        case .image(let node):
            return AnyView(renderImage(node))

        case .stack(let stack):
            return AnyView(renderStack(stack))
        }
    }

    @ViewBuilder
    private func renderImage(_ node: WidgetImageNode) -> some View {
        let base: some View = Group {
            if let cid = node.canvasId, let ui = canvasImages[cid] {
                Image(uiImage: ui)
                    .resizable()
                    .aspectRatio(contentMode: node.contentMode == "fill" ? .fill : .fit)
            } else if let symbol = node.sfSymbolName {
                let tint = node.tintColor.map { Color(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? .white
                Image(systemName: symbol)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundStyle(tint)
            } else if let b64 = node.remoteDataBase64,
                      let data = Data(base64Encoded: b64),
                      let ui = UIImage(data: data) {
                Image(uiImage: ui)
                    .resizable()
                    .aspectRatio(contentMode: node.contentMode == "fill" ? .fill : .fit)
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
            }
        }

        let sized = base
            .frame(
                width: node.imageSize.map { CGFloat($0.width) },
                height: node.imageSize.map { CGFloat($0.height) }
            )
            .clipShape(RoundedRectangle(cornerRadius: CGFloat(node.cornerRadius), style: .continuous))
            .opacity(node.opacity)

        if node.alignment == "center" {
            HStack { Spacer(minLength: 0); sized; Spacer(minLength: 0) }
        } else if node.alignment == "trailing" {
            HStack { Spacer(minLength: 0); sized }
        } else {
            sized
        }
    }

    @ViewBuilder
    private func renderStack(_ stack: WidgetStackNode) -> some View {
        let isHorizontal = stack.layout != "vertical"
        let inner: some View = Group {
            if !isHorizontal {
                VStack(alignment: horizontalAlign(stack.alignment), spacing: CGFloat(stack.spacing)) {
                    ForEach(Array(stack.children.enumerated()), id: \.offset) { _, child in
                        renderElement(child, inHorizontalStack: false)
                    }
                }
            } else {
                HStack(alignment: verticalAlign(stack.alignment), spacing: CGFloat(stack.spacing)) {
                    ForEach(Array(stack.children.enumerated()), id: \.offset) { _, child in
                        renderElement(child, inHorizontalStack: true)
                    }
                }
            }
        }

        let styled = inner
            .padding(stack.padding.map { EdgeInsets(top: $0.top, leading: $0.leading, bottom: $0.bottom, trailing: $0.trailing) } ?? EdgeInsets())
            .frame(
                width: stack.size.map { CGFloat($0.width) },
                height: stack.size.map { CGFloat($0.height) }
            )
            .background {
                if let bgImg = stack.backgroundImage {
                    renderBackgroundImage(bgImg)
                        .clipShape(RoundedRectangle(cornerRadius: CGFloat(stack.cornerRadius), style: .continuous))
                } else if let bg = stack.backgroundColor {
                    RoundedRectangle(cornerRadius: CGFloat(stack.cornerRadius), style: .continuous)
                        .fill(Color(hex: bg.hex(isDark: isDark), alpha: bg.alpha))
                } else if let grad = stack.backgroundGradient, !grad.colors.isEmpty {
                    RoundedRectangle(cornerRadius: CGFloat(stack.cornerRadius), style: .continuous)
                        .fill(makeGradient(grad))
                }
            }
            .overlay {
                if let border = stack.border {
                    RoundedRectangle(cornerRadius: CGFloat(stack.cornerRadius), style: .continuous)
                        .strokeBorder(Color(hex: border.color.hex(isDark: isDark), alpha: border.color.alpha), lineWidth: CGFloat(border.width))
                }
            }

        if let url = stack.url, !url.isEmpty, let onTapURL {
            Button {
                onTapURL(url)
            } label: {
                styled
            }
            .buttonStyle(.plain)
        } else {
            styled
        }
    }

    private func swiftUIFont(_ f: WidgetFontValue) -> Font {
        let weight: Font.Weight
        switch f.weight {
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
        let design: Font.Design
        switch f.design {
        case "monospaced": design = .monospaced
        case "rounded": design = .rounded
        default: design = .default
        }
        let font = Font.system(size: CGFloat(f.size), weight: weight, design: design)
        return f.isItalic ? font.italic() : font
    }

    private func frameAlignment(_ value: String) -> Alignment {
        switch value {
        case "center": return .center
        case "trailing": return .trailing
        default: return .leading
        }
    }

    private func verticalAlign(_ value: String) -> VerticalAlignment {
        switch value {
        case "top": return .top
        case "bottom": return .bottom
        default: return .center
        }
    }

    private func horizontalAlign(_ value: String) -> HorizontalAlignment {
        switch value {
        case "center": return .center
        case "trailing": return .trailing
        default: return .leading
        }
    }

    private func dateStyle(_ value: String) -> Text.DateStyle {
        switch value {
        case "time": return .time
        case "relative": return .relative
        case "offset": return .offset
        case "timer": return .timer
        default: return .date
        }
    }
}

struct WidgetLiveThumbnailView: View {
    let project: WidgetProject
    var family: WidgetFamily = .medium
    var wallpaper: WidgetWallpaper = .indigo
    @Environment(\.colorScheme) private var colorScheme
    private let cache = WidgetThumbnailCache.shared

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        let output = cache.output(for: project, family: family, isDark: isDark)
        ZStack {
            ScriptableStageView.wallpaperView(for: wallpaper)
            if let widget = output?.result.widget {
                RenderedWidgetCard(
                    widget: widget,
                    canvasImages: output?.canvasImages ?? [:],
                    family: family,
                    finish: .standard,
                    isDark: isDark
                )
                .scaleEffect(thumbnailScale(for: family))
                .allowsHitTesting(false)
            } else {
                VStack(spacing: 4) {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                    Text(family.shortLabel)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
        }
        .clipped()
        .task(id: "\(project.id.uuidString)-\(Int(project.updatedAt.timeIntervalSince1970))-\(family.rawValue)-\(isDark)") {
            await cache.ensureRendered(project: project, family: family, isDark: isDark)
        }
    }

    private func thumbnailScale(for family: WidgetFamily) -> CGFloat {
        switch family {
        case .small: return 0.44
        case .medium: return 0.34
        case .large: return 0.24
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: return 0.56
        }
    }
}

