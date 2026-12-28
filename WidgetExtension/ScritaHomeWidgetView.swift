import SwiftUI
import WidgetKit
import AppIntents
import UIKit
import ScritaCore

struct ScritaTimelineEntry: TimelineEntry {
    let date: Date
    let widgetId: String
    let widgetName: String
    let family: ScritaCore.WidgetFamily
    let allowNetwork: Bool
    let widget: RenderedWidget?
    let canvasImages: [String: UIImage]
    let errorMessage: String?
}

struct ScritaHomeWidgetView: View {
    let entry: ScritaTimelineEntry
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetFamily) private var systemFamily

    private var isDark: Bool { colorScheme == .dark }
    private var isLockScreen: Bool {
        switch systemFamily {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: return true
        default: return false
        }
    }

    private var defaultDeepLink: URL? {
        let encoded = entry.widgetId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? entry.widgetId
        return URL(string: "scrita://widget/\(encoded)")
    }

    private func resolvedURL(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "scrita" || scheme == "scriptable" else {
            return nil
        }
        return url
    }

    var body: some View {
        Group {
            if let widget = entry.widget {
                switch systemFamily {
                case .accessoryInline:
                    inlineView(widget)
                        .containerBackground(for: .widget) { Color.clear }
                        .widgetURL(resolvedURL(widget.url) ?? defaultDeepLink)
                case .accessoryCircular:
                    ZStack {
                        if widget.addAccessoryWidgetBackground {
                            AccessoryWidgetBackground()
                        }
                        contentStack(widget, isCircular: true)
                            .padding(4)
                    }
                    .widgetAccentable()
                    .containerBackground(for: .widget) { Color.clear }
                    .widgetURL(resolvedURL(widget.url) ?? defaultDeepLink)
                case .accessoryRectangular:
                    ZStack {
                        if widget.addAccessoryWidgetBackground {
                            AccessoryWidgetBackground()
                        }
                        contentStack(widget, isCircular: false)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                    }
                    .widgetAccentable()
                    .containerBackground(for: .widget) { Color.clear }
                    .widgetURL(resolvedURL(widget.url) ?? defaultDeepLink)
                default:
                    contentStack(widget, isCircular: false)
                        .padding(EdgeInsets(
                            top: widget.padding.top,
                            leading: widget.padding.leading,
                            bottom: widget.padding.bottom,
                            trailing: widget.padding.trailing
                        ))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .containerBackground(for: .widget) {
                            cardBackground(widget)
                        }
                        .widgetURL(resolvedURL(widget.url) ?? defaultDeepLink)
                }
            } else {
                VStack(spacing: 4) {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 16, weight: .semibold))
                    Text(entry.widgetName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    if let err = entry.errorMessage {
                        Text(err)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .containerBackground(for: .widget) {
                    isLockScreen ? AnyView(Color.clear) : AnyView(Color(hex: isDark ? "#0B0B0B" : "#F4F1EA"))
                }
                .widgetURL(defaultDeepLink)
            }
        }
    }

    @ViewBuilder
    private func inlineView(_ widget: RenderedWidget) -> some View {
        let collected = collectInlineParts(from: widget.children)
        let joined = collected.texts.joined(separator: " · ")
        if let symbol = collected.symbol {
            Label(joined.isEmpty ? entry.widgetName : joined, systemImage: symbol)
        } else {
            Text(joined.isEmpty ? entry.widgetName : joined)
        }
    }

    private func collectInlineParts(from elements: [WidgetElement]) -> (symbol: String?, texts: [String]) {
        var symbol: String?
        var texts: [String] = []
        func walk(_ list: [WidgetElement]) {
            for item in list {
                switch item {
                case .text(let node):
                    let t = node.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { texts.append(t) }
                case .date(let node):
                    let d = Date(timeIntervalSince1970: node.timestampMs / 1000.0)
                    let df = DateFormatter()
                    df.dateFormat = node.style == "time" ? "HH:mm" : "MM/dd"
                    texts.append(df.string(from: d))
                case .image(let node):
                    if symbol == nil, let sf = node.sfSymbolName { symbol = sf }
                case .stack(let stack):
                    walk(stack.children)
                case .progress(let prog):
                    walk(prog.children)
                default:
                    break
                }
            }
        }
        walk(elements)
        return (symbol, texts)
    }

    @ViewBuilder
    private func contentStack(_ widget: RenderedWidget, isCircular: Bool) -> some View {
        VStack(alignment: isCircular ? .center : .leading, spacing: isLockScreen ? min(widget.spacing, 3) : widget.spacing) {
            ForEach(Array(widget.children.enumerated()), id: \.offset) { _, element in
                renderElement(element, inHorizontalStack: false)
            }
        }
    }

    @ViewBuilder
    private func cardBackground(_ widget: RenderedWidget) -> some View {
        if let bgImg = widget.backgroundImage {
            renderBackgroundImage(bgImg)
        } else if let grad = widget.backgroundGradient, !grad.colors.isEmpty {
            makeGradient(grad)
        } else if let bg = widget.backgroundColor {
            Color(hex: bg.hex(isDark: isDark), alpha: bg.alpha)
        } else {
            Color(hex: isDark ? "#0B0B0B" : "#F4F1EA")
        }
    }

    @ViewBuilder
    private func renderBackgroundImage(_ node: WidgetImageNode) -> some View {
        if let cid = node.canvasId, let ui = entry.canvasImages[cid] {
            Image(uiImage: ui).resizable().aspectRatio(contentMode: .fill)
        } else if let b64 = node.remoteDataBase64,
                  let data = Data(base64Encoded: b64),
                  let ui = UIImage(data: data) {
            Image(uiImage: ui).resizable().aspectRatio(contentMode: .fill)
        } else {
            Color(hex: isDark ? "#0B0B0B" : "#F4F1EA")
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

    private func wrapLink<V: View>(_ view: V, url raw: String?) -> AnyView {
        if systemFamily == .systemMedium || systemFamily == .systemLarge,
           let url = resolvedURL(raw) {
            return AnyView(Link(destination: url) { view })
        }
        return AnyView(view)
    }

    private func renderElement(_ element: WidgetElement, inHorizontalStack: Bool) -> AnyView {
        switch element {
        case .spacer(let spacer):
            if let len = spacer.length {
                return inHorizontalStack
                    ? AnyView(Spacer(minLength: CGFloat(len)).frame(width: CGFloat(len)))
                    : AnyView(Spacer(minLength: CGFloat(len)).frame(height: CGFloat(len)))
            }
            return AnyView(Spacer(minLength: 0))

        case .text(let node):
            let color: Color = isLockScreen
                ? .primary
                : (node.textColor.map { Color(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? .primary)
            let base = Text(node.text)
                .font(swiftUIFont(node.font))
                .foregroundStyle(color.opacity(node.textOpacity))
                .multilineTextAlignment(textAlignment(node.alignment))
                .lineLimit(isLockScreen ? 1 : node.lineLimit)
                .minimumScaleFactor(CGFloat(isLockScreen ? min(0.72, node.minimumScaleFactor) : node.minimumScaleFactor))
            let aligned = inHorizontalStack ? AnyView(base) : AnyView(base.frame(maxWidth: .infinity, alignment: frameAlignment(node.alignment)))
            return wrapLink(aligned, url: node.url)

        case .date(let node):
            let date = Date(timeIntervalSince1970: node.timestampMs / 1000.0)
            let color: Color = isLockScreen
                ? .primary
                : (node.textColor.map { Color(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? .primary)
            let base = Text(date, style: dateStyle(node.style))
                .font(swiftUIFont(node.font))
                .foregroundStyle(color.opacity(node.textOpacity))
                .lineLimit(isLockScreen ? 1 : nil)
                .minimumScaleFactor(isLockScreen ? 0.72 : 1)
            let aligned = inHorizontalStack ? AnyView(base) : AnyView(base.frame(maxWidth: .infinity, alignment: frameAlignment(node.alignment)))
            return wrapLink(aligned, url: node.url)

        case .image(let node):
            return wrapLink(renderImage(node), url: node.url)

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
            if isLockScreen { return Color.primary.opacity(isToggle && isOn ? 0.25 : 0.12) }
            if isToggle && isOn { return Color(hex: "#D71921") }
            return Color.primary.opacity(isDark ? 0.16 : 0.08)
        }()
        let fgColor: Color = isLockScreen ? .primary : ((isToggle && isOn) ? .white : .primary)

        let pill = HStack(spacing: 4) {
            if isRefresh {
                Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .bold))
            } else if isToggle {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.system(size: 11, weight: .semibold))
            }
            Text(ctrl.title)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .lineLimit(1)
        }
        .foregroundStyle(fgColor)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(bgColor, in: Capsule())

        if !actionId.isEmpty {
            Button(intent: ScritaWidgetActionIntent(
                widgetId: entry.widgetId,
                actionId: actionId,
                isToggle: isToggle,
                nextIsOn: !isOn,
                allowNetwork: entry.allowNetwork,
                familyRaw: entry.family.rawValue
            )) {
                pill
            }
            .buttonStyle(.plain)
        } else {
            pill
        }
    }

    @ViewBuilder
    private func renderProgress(_ prog: WidgetProgressNode) -> some View {
        let frac = max(0, min(1, prog.value / 100.0))
        let pColor: Color = isLockScreen ? .primary : (prog.progressColor.map { Color(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? Color(hex: "#D71921"))
        let tColor: Color = isLockScreen ? Color.primary.opacity(0.2) : (prog.trackColor.map { Color(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? Color.primary.opacity(0.16))
        if prog.style == "linear" {
            let h = CGFloat(prog.thickness ?? 6)
            let w = CGFloat(prog.size?.width ?? 120)
            ZStack(alignment: .leading) {
                Capsule().fill(tColor)
                Capsule().fill(pColor).frame(width: max(h, w * CGFloat(frac)))
            }
            .frame(width: w, height: h)
        } else {
            let w = CGFloat(prog.size?.width ?? 40)
            let h = CGFloat(prog.size?.height ?? 40)
            let lw = CGFloat(prog.thickness ?? 4)
            ZStack {
                Circle().stroke(tColor, lineWidth: lw)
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
            if let cid = node.canvasId, let ui = entry.canvasImages[cid] {
                Image(uiImage: ui)
                    .resizable()
                    .aspectRatio(contentMode: node.contentMode == "fill" ? .fill : .fit)
            } else if let symbol = node.sfSymbolName {
                let tint: Color = isLockScreen ? .primary : (node.tintColor.map { Color(hex: $0.hex(isDark: isDark), alpha: $0.alpha) } ?? .primary)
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
                Image(systemName: "photo").foregroundStyle(.secondary)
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
                if isLockScreen {
                    if stack.backgroundColor != nil || stack.backgroundGradient != nil || stack.backgroundImage != nil {
                        RoundedRectangle(cornerRadius: CGFloat(stack.cornerRadius)).fill(Color.primary.opacity(0.10))
                    }
                } else if let bgImg = stack.backgroundImage {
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

        if let actionId = stack.actionId, !actionId.isEmpty {
            Button(intent: ScritaWidgetActionIntent(
                widgetId: entry.widgetId,
                actionId: actionId,
                isToggle: false,
                nextIsOn: false,
                allowNetwork: entry.allowNetwork,
                familyRaw: entry.family.rawValue
            )) {
                styled
            }
            .buttonStyle(.plain)
        } else {
            wrapLink(styled, url: stack.url)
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
        let size = isLockScreen ? min(f.size, systemFamily == .accessoryInline ? 16 : 28) : f.size
        let font = Font.system(size: CGFloat(size), weight: weight, design: design)
        return f.isItalic ? font.italic() : font
    }

    private func textAlignment(_ value: String) -> TextAlignment {
        switch value {
        case "center": return .center
        case "trailing": return .trailing
        default: return .leading
        }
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
