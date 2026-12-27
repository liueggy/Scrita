import SwiftUI
import UIKit
import ScritaCore

struct ScriptableStageView: View {
    let output: ExecutedWidgetOutput?
    let family: WidgetFamily
    let wallpaper: WidgetWallpaper
    let finish: WidgetFinish
    let isRunning: Bool
    var expanded = false
    var onTapURL: ((String) -> Void)? = nil
    var onWidgetAction: ((String, Bool?) -> Void)? = nil
    @Environment(\.colorScheme) private var colorScheme

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        ZStack {
            Self.wallpaperView(for: wallpaper)
            Group {
                if let widget = output?.result.widget {
                    GeometryReader { proxy in
                        let size = family.previewSize
                        let fit = min((proxy.size.width - 20) / CGFloat(size.width), (proxy.size.height - 20) / CGFloat(size.height))
                        let scale = min(max(0.1, fit), expanded ? 2 : scaleFactor(for: family))
                        RenderedWidgetCard(
                            widget: widget,
                            canvasImages: output?.canvasImages ?? [:],
                            family: family,
                            finish: finish,
                            isDark: isDark,
                            onTapURL: onTapURL,
                            onWidgetAction: onWidgetAction
                        )
                        .scaleEffect(scale)
                        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                    }
                } else if let result = output?.result, !isRunning {
                    VStack(spacing: 8) {
                        Image(systemName: result.errorMessage == nil ? "checkmark.circle" : "exclamationmark.triangle")
                            .font(.title2)
                        Text(result.errorMessage == nil ? "已运行，未输出组件" : "运行失败")
                            .font(.subheadline.weight(.semibold))
                        Text(result.errorMessage ?? "请使用 Script.setWidget 或 presentMedium 等方法")
                            .font(.caption.monospaced()).lineLimit(2).multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 16)
                    .foregroundStyle(Self.isLightBackdrop(wallpaper) ? Color.black : Color.white)
                } else if !isRunning {
                    Label("等待运行", systemImage: "play.circle")
                        .foregroundStyle(Self.isLightBackdrop(wallpaper) ? Color.black : Color.white)
                } else {
                    ProgressView()
                        .tint(Self.isLightBackdrop(wallpaper) ? .secondary : .white)
                }
            }
            .opacity(isRunning ? 0.65 : 1.0)
            .animation(.easeInOut(duration: 0.2), value: isRunning)
        }
        .frame(maxWidth: .infinity)
        .frame(height: stageHeight)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Self.isLightBackdrop(wallpaper) ? Color.black.opacity(0.08) : Color.white.opacity(0.10), lineWidth: 0.75)
        )
    }

    private var stageHeight: CGFloat {
        if expanded { return family.isLockScreen ? 204 : (family == .large ? 390 : 298) }
        switch family {
        case .large: return 226
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: return 138
        case .small, .medium: return 188
        }
    }

    private func scaleFactor(for family: WidgetFamily) -> CGFloat {
        switch family {
        case .small: return 0.96
        case .medium: return 0.94
        case .large: return 0.57
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: return 1.15
        }
    }

    static func isLightBackdrop(_ wallpaper: WidgetWallpaper) -> Bool {
        switch wallpaper {
        case .minimal, .sunset, .ocean: return true
        case .obsidian, .indigo, .aurora: return false
        }
    }

    /// Flat matte studio backdrop with subtle Nothing-inspired dot-matrix grid (zero gradients).
    static func wallpaperView(for wallpaper: WidgetWallpaper) -> some View {
        let base: Color
        let dot: Color
        switch wallpaper {
        case .minimal:
            base = Color(hex: "#ECE8DF")
            dot = Color(hex: "#181817").opacity(0.09)
        case .sunset:
            base = Color(hex: "#E1DCD1")
            dot = Color(hex: "#181817").opacity(0.10)
        case .ocean:
            base = Color(hex: "#F6F6F4")
            dot = Color(hex: "#181817").opacity(0.08)
        case .obsidian:
            base = Color(hex: "#111110")
            dot = Color.white.opacity(0.10)
        case .indigo:
            base = Color(hex: "#1D1E20")
            dot = Color.white.opacity(0.10)
        case .aurora:
            base = Color(hex: "#101915")
            dot = Color.white.opacity(0.10)
        }
        return ZStack {
            base
            Canvas { context, size in
                let pitch: CGFloat = 14
                let r: CGFloat = 1.0
                var y: CGFloat = pitch * 0.5
                while y < size.height {
                    var x: CGFloat = pitch * 0.5
                    while x < size.width {
                        context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(dot))
                        x += pitch
                    }
                    y += pitch
                }
            }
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
    var onWidgetAction: ((String, Bool?) -> Void)? = nil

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
                .strokeBorder(Color.black.opacity(isDark ? 0.35 : 0.08), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(family.isLockScreen ? 0.08 : 0.14), radius: 10, y: 4)
        .saturation(finish == .tinted ? 0.42 : 1.0)

        if let url = widget.url, !url.isEmpty, let onTapURL {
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

    private func linked<V: View>(_ view: V, to url: String?) -> AnyView {
        guard let url, !url.isEmpty, let onTapURL else { return AnyView(view) }
        return AnyView(Button { onTapURL(url) } label: { view }.buttonStyle(.plain))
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
                return linked(baseText, to: node.url)
            }
            return linked(baseText.frame(maxWidth: .infinity, alignment: frameAlignment(node.alignment)), to: node.url)

        case .date(let node):
            let date = Date(timeIntervalSince1970: node.timestampMs / 1000.0)
            let color = node.textColor.map { Color(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? .white
            let baseDate = Text(date, style: dateStyle(node.style))
                .font(swiftUIFont(node.font))
                .foregroundStyle(color.opacity(node.textOpacity))
            if inHorizontalStack {
                return linked(baseDate, to: node.url)
            }
            return linked(baseDate.frame(maxWidth: .infinity, alignment: frameAlignment(node.alignment)), to: node.url)

        case .image(let node):
            return linked(renderImage(node), to: node.url)

        case .stack(let stack):
            return AnyView(renderStack(stack))

        case .control(let ctrl):
            return AnyView(renderControl(ctrl))

        case .progress(let prog):
            return AnyView(renderProgress(prog))
        }
    }

    @ViewBuilder
    private func renderControl(_ ctrl: WidgetControlNode) -> some View {
        let isToggle = ctrl.kind == "toggle"
        let isRefresh = ctrl.kind == "refresh"
        let isOn = ctrl.isOn ?? false
        let actionId = isRefresh ? "__refresh__" : (ctrl.actionId ?? "")
        let bgColor: Color = {
            if isToggle && isOn { return Color(hex: "#D71921") }
            return Color.primary.opacity(isDark ? 0.16 : 0.08)
        }()
        let fgColor: Color = (isToggle && isOn) ? .white : (isDark ? .white : Color(hex: "#181817"))

        let pill = HStack(spacing: 5) {
            if isRefresh {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .bold))
            } else if isToggle {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 11, weight: .semibold))
            }
            Text(ctrl.title)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .lineLimit(1)
        }
        .foregroundStyle(fgColor)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(bgColor, in: Capsule())
        .overlay(
            Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
        )

        if let onWidgetAction, !actionId.isEmpty {
            Button {
                onWidgetAction(actionId, isToggle ? !isOn : nil)
            } label: {
                pill.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(ctrl.title)
            .accessibilityValue(isToggle ? (isOn ? "开" : "关") : "")
            .accessibilityIdentifier("widget.action." + actionId)
        } else {
            pill
        }
    }

    @ViewBuilder
    private func renderProgress(_ prog: WidgetProgressNode) -> some View {
        let frac = max(0, min(1, prog.value / 100.0))
        let pColor = prog.progressColor.map { Color(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? Color(hex: "#D71921")
        let tColor = prog.trackColor.map { Color(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? Color.primary.opacity(0.16)
        if prog.style == "linear" {
            let h = CGFloat(prog.thickness ?? 6)
            let w = CGFloat(prog.size?.width ?? 120)
            ZStack(alignment: .leading) {
                Capsule().fill(tColor)
                Capsule().fill(pColor)
                    .frame(width: max(h, w * CGFloat(frac)))
            }
            .frame(width: w, height: h)
        } else {
            let w = CGFloat(prog.size?.width ?? 40)
            let h = CGFloat(prog.size?.height ?? 40)
            let lw = CGFloat(prog.thickness ?? 4)
            ZStack {
                Circle()
                    .stroke(tColor, lineWidth: lw)
                Circle()
                    .trim(from: 0, to: CGFloat(frac))
                    .stroke(pColor, style: StrokeStyle(lineWidth: lw, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if !prog.children.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(prog.children.enumerated()), id: \.offset) { _, child in
                            renderElement(child, inHorizontalStack: false)
                        }
                    }
                }
            }
            .frame(width: w, height: h)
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

        if let actionId = stack.actionId, !actionId.isEmpty, let onWidgetAction {
            Button {
                onWidgetAction(actionId, nil)
            } label: {
                styled
            }
            .buttonStyle(.plain)
        } else if let url = stack.url, !url.isEmpty, let onTapURL {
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
    var wallpaper: WidgetWallpaper = .minimal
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
                        .foregroundStyle(ScriptableStageView.isLightBackdrop(wallpaper) ? Color.black.opacity(0.45) : Color.white.opacity(0.6))
                    Text(family.shortLabel)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(ScriptableStageView.isLightBackdrop(wallpaper) ? Color.black.opacity(0.35) : Color.white.opacity(0.45))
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
        case .small: return 0.56
        case .medium: return 0.44
        case .large: return 0.28
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: return 0.68
        }
    }
}

