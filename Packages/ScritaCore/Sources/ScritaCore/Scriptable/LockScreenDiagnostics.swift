import Foundation

extension ScriptableLinter {
    /// Inspect the rendered tree. This is a conservative layout check, not a
    /// pixel measurement. Never place widget contents or URLs in diagnostics.
    public static func lockScreenDiagnostics(widget: RenderedWidget, family: WidgetFamily) -> [ScriptableDiagnostic] {
        guard family.isLockScreen else { return [] }
        let bounds = family.previewSize
        let inline = family == .accessoryInline
        let maxRows = inline ? 1 : (family == .accessoryCircular ? 2 : 3)
        var oversized = false
        var actionable = false
        var multipleLines = false
        func link(_ url: String?) {
            if let url, PreviewLink(url) != nil { actionable = true }
        }
        func measure(_ size: WidgetSizeValue?) {
            if let size, size.width > bounds.width || size.height > bounds.height { oversized = true }
        }
        func rows(in children: [WidgetElement], horizontal: Bool = false) -> Int {
            var count = 0
            for element in children {
                let units: Int
                switch element {
                case .text(let text):
                    link(text.url)
                    if text.text.rangeOfCharacter(from: .newlines) != nil { multipleLines = true }
                    let em = text.text.reduce(0.0) { $0 + ($1.isASCII ? 0.6 : 1) }
                    if em * text.font.size * 0.68 > bounds.width { oversized = true }
                    units = text.text.isEmpty ? 0 : 1
                case .date(let date):
                    link(date.url)
                    units = 1
                case .image(let image):
                    link(image.url)
                    measure(image.imageSize)
                    units = 1
                case .control(let control):
                    if control.kind == "refresh" || control.actionId?.isEmpty == false { actionable = true }
                    units = 1
                case .progress(let progress):
                    measure(progress.size)
                    units = max(1, rows(in: progress.children))
                case .stack(let stack):
                    link(stack.url)
                    if stack.actionId?.isEmpty == false { actionable = true }
                    measure(stack.size)
                    units = rows(in: stack.children, horizontal: stack.layout != "vertical")
                case .spacer:
                    units = 0
                }
                count = horizontal ? max(count, units) : count + units
            }
            return count
        }
        link(widget.url)
        let count = rows(in: widget.children)
        var findings: [ScriptableDiagnostic] = []
        func warn(_ id: String, _ title: String, _ suggestion: String) {
            findings.append(.init(id: "lock-" + id, severity: .warning, title: title, suggestion: suggestion))
        }
        if count == 0 {
            warn("empty", "锁屏组件没有内容", "请在 \(family.rawValue) 分支中添加一个短标签或主要数值。")
        } else if count > maxRows || multipleLines {
            warn("density", "锁屏信息可能过多", "\(family.displayName)建议最多保留 \(maxRows) 行，文字使用 lineLimit = 1。")
        }
        if oversized {
            warn("overflow", "内容可能超出锁屏边界", "在 \(Int(bounds.width)) × \(Int(bounds.height)) 以内排版，缩短文字或减小图片和容器尺寸。")
        }
        if !actionable && count > 0 {
            warn("no-action", "未检测到可用的点击入口", "如果需要交互，可为整个组件设置 widget.url。纯展示组件可忽略此提示。")
        }
        return findings
    }
}
