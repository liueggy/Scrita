import Foundation

public enum ScriptableDiagnosticSeverity: String, Codable, Sendable {
    case error
    case warning
    case pass
}

public struct ScriptableDiagnostic: Identifiable, Equatable, Sendable {
    public let id: String
    public let severity: ScriptableDiagnosticSeverity
    public let title: String
    public let suggestion: String
    public let line: Int?

    public init(id: String, severity: ScriptableDiagnosticSeverity, title: String, suggestion: String, line: Int? = nil) {
        self.id = id
        self.severity = severity
        self.title = title
        self.suggestion = suggestion
        self.line = line
    }
}

public enum ScriptableLinter {
    public static func analyze(code: String) -> [ScriptableDiagnostic] {
        var results: [ScriptableDiagnostic] = []
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        // 1. Forbidden browser DOM APIs
        let forbidden: [(token: String, label: String, tip: String)] = [
            ("document.", "使用了浏览器 DOM (`document.`)", "Scriptable 不支持 DOM，请改用 ListWidget / WidgetStack。"),
            ("window.", "使用了浏览器全局对象 (`window.`)", "请移除 window 引用。"),
            ("localStorage", "使用了 `localStorage`", "请改用 FileManager.local() 或 Keychain 持久化状态。"),
            ("XMLHttpRequest", "使用了 `XMLHttpRequest`", "请改用 Scriptable 的 new Request(url).loadJSON()。"),
            ("fetch(", "使用了浏览器 `fetch()`", "Scriptable 无 fetch，请改用 await new Request(url).loadJSON()。")
        ]
        for (idx, lineText) in lines.enumerated() {
            let trimmed = lineText.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("//") || trimmed.hasPrefix("*") { continue }
            for rule in forbidden where lineText.contains(rule.token) {
                results.append(ScriptableDiagnostic(
                    id: "dom-\(rule.token)-\(idx)",
                    severity: .error,
                    title: rule.label,
                    suggestion: rule.tip,
                    line: idx + 1
                ))
            }
        }

        // 2. Script output registration
        let hasSetWidget = code.contains("Script.setWidget")
        let hasPresent = code.contains(".presentSmall") || code.contains(".presentMedium") || code.contains(".presentLarge") || code.contains(".presentAccessory")
        if hasSetWidget || hasPresent {
            results.append(ScriptableDiagnostic(
                id: "output-ok",
                severity: .pass,
                title: "已配置组件输出",
                suggestion: hasPresent ? "同时支持桌面挂载与 Scriptable 内直接预览。" : "已调用 Script.setWidget。"
            ))
        } else {
            results.append(ScriptableDiagnostic(
                id: "output-missing",
                severity: .warning,
                title: "缺少 Script.setWidget / present* 输出",
                suggestion: "桌面组件需调用 Script.setWidget(w)，应用内运行需调用 await w.presentMedium()。"
            ))
        }

        // 3. In-app preview branch
        if hasSetWidget && !hasPresent {
            results.append(ScriptableDiagnostic(
                id: "no-inapp-preview",
                severity: .warning,
                title: "导入 Scriptable 直接点运行可能无反应",
                suggestion: "建议判断 config.runsInWidget，否则调用 await w.presentMedium()。"
            ))
        }

        // 4. Script.complete()
        if code.contains("Script.complete") {
            results.append(ScriptableDiagnostic(
                id: "complete-ok",
                severity: .pass,
                title: "已调用 Script.complete()",
                suggestion: "系统小组件刷新完成后会正常释放内存。"
            ))
        } else {
            results.append(ScriptableDiagnostic(
                id: "complete-missing",
                severity: .warning,
                title: "缺少 Script.complete()",
                suggestion: "建议在脚本末尾调用 Script.complete()。"
            ))
        }

        // 5. Retina DrawContext
        if code.contains("new DrawContext()") {
            if code.contains("respectScreenScale") {
                results.append(ScriptableDiagnostic(
                    id: "drawctx-retina",
                    severity: .pass,
                    title: "DrawContext 已开启 Retina 渲染",
                    suggestion: "真机图形与文字边缘保持清晰。"
                ))
            } else {
                results.append(ScriptableDiagnostic(
                    id: "drawctx-blurry",
                    severity: .warning,
                    title: "DrawContext 未开启 respectScreenScale",
                    suggestion: "建议加上 ctx.respectScreenScale = true，避免真机 1x 发虚。"
                ))
            }
        }

        // 6. Network try/catch safety
        if code.contains("new Request(") && !code.contains("try") {
            results.append(ScriptableDiagnostic(
                id: "net-unwrapped",
                severity: .warning,
                title: "网络请求未包裹 try/catch",
                suggestion: "建议提供离线默认数据，防止断网导致整个组件白屏。"
            ))
        }

        // 7. DrawContext memory safety check (~30MB iOS widget limit)
        if code.contains("new DrawContext()") {
            let sizePattern = #"new\s+Size\(\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)\s*\)"#
            if let regex = try? NSRegularExpression(pattern: sizePattern) {
                let ns = code as NSString
                let matches = regex.matches(in: code, range: NSRange(location: 0, length: ns.length))
                for m in matches where m.numberOfRanges >= 3 {
                    let w = Double(ns.substring(with: m.range(at: 1))) ?? 0
                    let h = Double(ns.substring(with: m.range(at: 2))) ?? 0
                    if w > 600 || h > 600 {
                        guard let match = Range(m.range, in: code) else { continue }
                        let lineNum = code[..<match.lowerBound].filter { $0 == "\n" }.count + 1
                        results.append(ScriptableDiagnostic(
                            id: "drawctx-oversize-\(lineNum)",
                            severity: .warning,
                            title: "DrawContext 画布过大 (\(ns.substring(with: m.range(at: 1)))×\(ns.substring(with: m.range(at: 2))))",
                            suggestion: "iOS 小组件内存上限约 30MB，建议将画布尺寸控制在 600pt 以内。",
                            line: lineNum
                        ))
                        break
                    }
                }
            }
        }

        // 8. iOS 17+ native interactive controls detection
        let hasIOS17Interactive = code.contains(".addButton(") ||
            code.contains(".addToggle(") ||
            code.contains(".addRefreshButton(") ||
            code.contains(".setAction(") ||
            code.contains(".addProgress(")
        if hasIOS17Interactive {
            results.append(ScriptableDiagnostic(
                id: "ios17-interactive",
                severity: .pass,
                title: "已启用 iOS 17+ 原生交互/进度控件",
                suggestion: "兼容 Scriptable 新版原生按钮、开关、刷新与进度指示器。"
            ))
        }

        // 9. Multi-family adaptation
        if code.contains("config.widgetFamily") {
            results.append(ScriptableDiagnostic(
                id: "family-ok",
                severity: .pass,
                title: "已适配多尺寸布局",
                suggestion: "检测到 config.widgetFamily 分支。"
            ))
        }

        return results
    }

    public static func ensureInAppPreviewWrapper(code: String) -> String {
        if code.contains("config.runsInWidget") || code.contains(".presentMedium") || code.contains(".presentSmall") || code.contains(".presentLarge") {
            return code
        }
        let pattern = #"Script\.setWidget\(\s*([A-Za-z_$][A-Za-z0-9_$]*)\s*\)\s*;?"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: code, range: NSRange(location: 0, length: (code as NSString).length)),
              match.numberOfRanges >= 2 else {
            return code
        }
        let ns = code as NSString
        let varName = ns.substring(with: match.range(at: 1))
        let replacement = """
        if (config.runsInWidget) {
          Script.setWidget(\(varName));
        } else {
          if (typeof config !== "undefined" && config.widgetFamily === "small") await \(varName).presentSmall();
          else if (typeof config !== "undefined" && config.widgetFamily === "large") await \(varName).presentLarge();
          else await \(varName).presentMedium();
        }
        """
        return ns.replacingCharacters(in: match.range, with: replacement)
    }

    /// Applies deterministic 0-token safety fixes: in-app preview branch, Retina DrawContext, and Script.complete().
    public static func applyAllSafeFixes(code: String) -> String {
        var result = ensureInAppPreviewWrapper(code: code)

        if result.contains("new DrawContext()") && !result.contains("respectScreenScale") {
            let pattern = #"^([ \t]*)(?:const|let|var)\s+([A-Za-z_$][A-Za-z0-9_$]*)\s*=\s*new\s+DrawContext\(\)\s*;?.*$"#
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) {
                let ns = result as NSString
                let matches = regex.matches(in: result, range: NSRange(location: 0, length: ns.length)).reversed()
                var mutable = result
                for m in matches where m.numberOfRanges >= 3 {
                    let indent = ns.substring(with: m.range(at: 1))
                    let varName = ns.substring(with: m.range(at: 2))
                    let fullLine = ns.substring(with: m.range)
                    let injected = "\(fullLine)\n\(indent)\(varName).respectScreenScale = true;"
                    if let range = Range(m.range, in: mutable) {
                        mutable.replaceSubrange(range, with: injected)
                    }
                }
                result = mutable
            }
        }

        if !result.contains("Script.complete") {
            if !result.hasSuffix("\n") { result += "\n" }
            result += "Script.complete();\n"
        }
        return result
    }
}

public enum DiffLineKind: String, Sendable {
    case unchanged
    case added
    case removed
}

public struct DiffLine: Identifiable, Equatable, Sendable {
    public let id: Int
    public let kind: DiffLineKind
    public let lineNumber: Int?
    public let text: String

    public init(id: Int, kind: DiffLineKind, lineNumber: Int?, text: String) {
        self.id = id
        self.kind = kind
        self.lineNumber = lineNumber
        self.text = text
    }
}

public enum CodeDiffEngine {
    /// Computes line-level diff via LCS (bounded safely for instant mobile rendering).
    public static func computeLineDiff(oldCode: String, newCode: String) -> [DiffLine] {
        let oldLines = oldCode.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let newLines = newCode.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        // For very large files, fall back to fast prefix/suffix/set diff
        if oldLines.count > 450 || newLines.count > 450 {
            return fastDiff(oldLines: oldLines, newLines: newLines)
        }

        let m = oldLines.count
        let n = newLines.count
        var dp = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)
        if m > 0 && n > 0 {
            for i in stride(from: m - 1, through: 0, by: -1) {
                for j in stride(from: n - 1, through: 0, by: -1) {
                    if oldLines[i] == newLines[j] {
                        dp[i][j] = 1 + dp[i + 1][j + 1]
                    } else {
                        dp[i][j] = max(dp[i + 1][j], dp[i][j + 1])
                    }
                }
            }
        }

        var result: [DiffLine] = []
        var i = 0, j = 0, nextId = 0
        while i < m && j < n {
            if oldLines[i] == newLines[j] {
                result.append(DiffLine(id: nextId, kind: .unchanged, lineNumber: j + 1, text: newLines[j]))
                i += 1; j += 1; nextId += 1
            } else if dp[i + 1][j] >= dp[i][j + 1] {
                result.append(DiffLine(id: nextId, kind: .removed, lineNumber: i + 1, text: oldLines[i]))
                i += 1; nextId += 1
            } else {
                result.append(DiffLine(id: nextId, kind: .added, lineNumber: j + 1, text: newLines[j]))
                j += 1; nextId += 1
            }
        }
        while i < m {
            result.append(DiffLine(id: nextId, kind: .removed, lineNumber: i + 1, text: oldLines[i]))
            i += 1; nextId += 1
        }
        while j < n {
            result.append(DiffLine(id: nextId, kind: .added, lineNumber: j + 1, text: newLines[j]))
            j += 1; nextId += 1
        }
        return result
    }

    private static func fastDiff(oldLines: [String], newLines: [String]) -> [DiffLine] {
        var result: [DiffLine] = []
        var nextId = 0
        let oldSet = Set(oldLines)
        let newSet = Set(newLines)
        for (idx, line) in oldLines.enumerated() where !newSet.contains(line) {
            result.append(DiffLine(id: nextId, kind: .removed, lineNumber: idx + 1, text: line))
            nextId += 1
        }
        for (idx, line) in newLines.enumerated() {
            let kind: DiffLineKind = oldSet.contains(line) ? .unchanged : .added
            result.append(DiffLine(id: nextId, kind: kind, lineNumber: idx + 1, text: line))
            nextId += 1
        }
        return result
    }
}
