import Foundation

public enum ScriptableURLBuilder {
    public static func sanitizedFilename(from name: String, mode: ExportFilenameMode) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? "ScritaWidget" : trimmed
        let invalidChars = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleaned = base.unicodeScalars.map { invalidChars.contains($0) ? "-" : String($0) }.joined()
        if mode == .original {
            return cleaned.hasSuffix(".js") ? cleaned : "\(cleaned).js"
        }
        let ascii = cleaned
            .applyingTransform(.toLatin, reverse: false)?
            .applyingTransform(.stripDiacritics, reverse: false) ?? cleaned
        let slug = ascii
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        let finalBase = slug.isEmpty ? "scrita-widget" : slug
        return "\(finalBase).js"
    }

    public static func scriptName(fromFilename filename: String) -> String {
        filename.hasSuffix(".js") ? String(filename.dropLast(3)) : filename
    }

    public static func buildURL(mode: ScriptableJumpMode, scriptName: String, openEditor: Bool = true) -> URL? {
        switch mode {
        case .add:
            return URL(string: "scriptable:///add")
        case .open:
            let encoded = encodePathSegment(scriptName)
            return URL(string: "scriptable:///open/\(encoded)")
        case .run:
            let encoded = encodePathSegment(scriptName)
            let query = openEditor ? "?openEditor=true" : ""
            return URL(string: "scriptable:///run/\(encoded)\(query)")
        }
    }

    private static func encodePathSegment(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#[]@!$&'()*+,;=")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

public enum ScriptableCodeExtractor {
    public static func extractJavaScript(from response: String) -> String? {
        let reply = AssistantReply(response)
        guard !reply.hasOpenFence, reply.scripts.count == 1, reply.patches.isEmpty,
              let script = reply.scripts.first, !script.isEmpty else { return nil }
        return script
    }

    public static func diffSummary(oldCode: String, newCode: String) -> String {
        let oldLines = oldCode.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let newLines = newCode.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let oldSet = Set(oldLines)
        let newSet = Set(newLines)
        let added = newLines.filter { !oldSet.contains($0) }.count
        let removed = oldLines.filter { !newSet.contains($0) }.count
        return "+\(added) / -\(removed)"
    }

    /// Replaces the shared Scrita kit prelude with a tiny marker to save ~800 input tokens per turn.
    public static func compressKit(in code: String) -> (compressed: String, kitBlock: String?) {
        let startMarker = "// ── Scrita kit"
        let endMarker = "// ── end kit ──"
        guard let start = code.range(of: startMarker),
              let end = code.range(of: endMarker, range: start.upperBound..<code.endIndex) else {
            return (code, nil)
        }
        let kitBlock = String(code[start.lowerBound..<end.upperBound])
        var compressed = code
        compressed.replaceSubrange(start.lowerBound..<end.upperBound, with: "// [SCRITA_KIT]")
        return (compressed, kitBlock)
    }

    /// Applies either a compact ```patch block (`<<< / === / >>>`) or a full/kit-marker ```javascript block.
    public static func applyAIResponse(_ response: String, to currentCode: String) -> (code: String, mode: String)? {
        AssistantReply(response).applying(to: currentCode)
    }

    static func rehydrateKit(in code: String, preservingFrom currentCode: String) -> String {
        let markers = ["// [SCRITA_KIT]", "// [USE_SCRITA_KIT]"]
        guard let marker = markers.first(where: { code.contains($0) }) else {
            return code
        }
        let kitToUse: String
        if let existingKit = compressKit(in: currentCode).kitBlock {
            kitToUse = existingKit
        } else {
            kitToUse = WidgetTemplates.kit.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return code.replacingOccurrences(of: marker, with: kitToUse)
    }

    static func applyPatchBody(_ patchBody: String, to currentCode: String) -> String? {
        let hunkPattern = #"<<<\r?\n([\s\S]*?)\r?\n===\r?\n([\s\S]*?)\r?\n>>>"#
        guard let hunkRegex = try? NSRegularExpression(pattern: hunkPattern) else { return nil }
        let pns = patchBody as NSString
        let matches = hunkRegex.matches(in: patchBody, range: NSRange(location: 0, length: pns.length))
        guard !matches.isEmpty else { return nil }

        var updated = currentCode
        var end = 0
        for match in matches {
            let gap = pns.substring(with: NSRange(location: end, length: match.range.location - end))
            guard gap.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            end = NSMaxRange(match.range)
            let search = pns.substring(with: match.range(at: 1))
            let replace = pns.substring(with: match.range(at: 2))
            guard !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            if let range = updated.range(of: search) {
                updated.replaceSubrange(range, with: replace)
            } else if let linePatched = replaceTrimmedLines(in: updated, search: search, replace: replace) {
                updated = linePatched
            } else {
                return nil
            }
        }
        guard pns.substring(from: end).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return updated
    }

    private static func replaceTrimmedLines(in source: String, search: String, replace: String) -> String? {
        let srcLines = source.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let needleLines = search.split(separator: "\n", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard !needleLines.isEmpty, needleLines.count <= srcLines.count else { return nil }

        for i in 0...(srcLines.count - needleLines.count) {
            var matched = true
            for j in 0..<needleLines.count {
                if srcLines[i + j].trimmingCharacters(in: .whitespaces) != needleLines[j] {
                    matched = false
                    break
                }
            }
            if matched {
                var out = srcLines
                out.replaceSubrange(i..<(i + needleLines.count), with: replace.split(separator: "\n", omittingEmptySubsequences: false).map(String.init))
                return out.joined(separator: "\n")
            }
        }
        return nil
    }
}

public enum TokenEstimator {
    /// Fast offline heuristic (CJK ≈ 1.5 tok/char, ASCII/code ≈ 0.25 tok/char).
    public static func estimateTokens(_ text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        var cjk = 0
        var other = 0
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) || (0x3000...0x303F).contains(v) || (0xFF00...0xFFEF).contains(v) {
                cjk += 1
            } else {
                other += 1
            }
        }
        let est = Int((Double(cjk) * 1.5 + Double(other) / 4.0).rounded(.up))
        return max(1, est)
    }

    public static func estimateRequestTokens(systemPrompt: String, messages: [ChatMessage], maxHistory: Int = 6) -> Int {
        let slice = Array(messages.suffix(maxHistory))
        let historyChars = slice.reduce(systemPrompt) { acc, m in acc + "\n" + m.text }
        return estimateTokens(historyChars)
    }
}

public enum ScriptablePromptBuilder {
    static let omittedSource = "// [SCRITA_OMITTED]"

    /// Keep both setup and final output. With compression disabled even the
    /// largest built-in template, including its helpers, fits in full.
    static func sourceExcerpt(_ code: String, tokenSaver: Bool) -> String {
        let budget = tokenSaver ? 6000 : 24000
        guard code.count > budget else { return code }
        return String(code.prefix(budget / 2)) + "\n" + omittedSource + "\n" + String(code.suffix(budget / 2))
    }

    /// Deterministic keyword router returning only 1-3 compact API lines relevant to the prompt.
    public static func smartReferenceHints(for userPrompt: String) -> String {
        let q = userPrompt.lowercased()
        var hints: [String] = []

        if ["登录", "账户", "令牌", "token", "login", "auth"].contains(where: q.contains) {
            hints.append("Login: in config.runsInApp use Alert.addSecureTextField and await presentAlert() (cancel=-1). Verify HTTPS Request.response.statusCode before Keychain.set. Never log credentials or put them in code, parameters or URLs. WebView and Request cookies are separate.")
        }
        if q.contains("日历") || q.contains("日程") || q.contains("提醒") || q.contains("待办") || q.contains("calendar") || q.contains("reminder") {
            hints.append("Calendar/Reminder: await CalendarEvent.today() -> [{title,startDate,endDate,isAllDay,calendar:{title,color}}]; await Reminder.allIncomplete() -> [{title,isCompleted,dueDate}].")
        }
        if q.contains("按钮") || q.contains("开关") || q.contains("点击") || q.contains("交互") || q.contains("打卡") || q.contains("button") || q.contains("toggle") {
            hints.append("iOS17 interactive: w/stack.addButton(t,{id}), addToggle(t,isOn,{id}), addRefreshButton(t), stack.setAction(t,{id}); read args.widgetAction?.id/isOn + fallback args.queryParameters.")
        }
        if q.contains("进度") || q.contains("圆环") || q.contains("条") || q.contains("图表") || q.contains("折线") || q.contains("柱状") || q.contains("热力") || q.contains("chart") || q.contains("progress") {
            hints.append("Progress/Charts: stack.addProgress(0-100,{style:'circular'|'linear',progressColor,trackColor,thickness}) or DrawContext with respectScreenScale=true (keep <=600pt).")
        }
        if q.contains("接口") || q.contains("api") || q.contains("请求") || q.contains("天气") || q.contains("汇率") || q.contains("股票") || q.contains("weather") || q.contains("json") {
            hints.append("Network: try { const r=new Request(url); r.timeoutInterval=6; const j=await r.loadJSON(); } catch {} with cached/mock offline fallback via FileManager.local().")
        }
        if ["系统", "电量", "充电", "日历", "待办", "日程", "提醒", "触感", "定位", "位置", "通知", "剪贴板",
            "clipboard", "haptic", "location", "notification", "device", "battery"].contains(where: q.contains) {
            hints.append("Scrita: " + SystemCapability.allCases.map(\.api).joined(separator: ", ") + ". Use config.scritaDeviceLive === false for sample devices. In app check config.scritaSystemCapabilities when present. Never request live data or side effects in automatic preview.")
        }
        if q.contains("图标") || q.contains("icon") || q.contains("symbol") {
            hints.append("Verified SF Symbols: bolt.fill, sun.max.fill, cpu, calendar, checkmark.circle.fill, chart.bar.fill, battery.100, flame.fill, terminal.fill, globe.")
        }
        return hints.joined(separator: "\n")
    }

    public static func systemPrompt(
        extra: String,
        currentCode: String? = nil,
        targetFamily: WidgetFamily? = nil,
        tokenSaver: Bool = true,
        userHint: String? = nil
    ) -> String {
        var prompt = """
        You are Scrita, an iOS Scriptable widget engineer.
        Output ES6 JS for Scriptable (`ListWidget`). No DOM/window/fetch/localStorage.
        Visual style: flat Nothing/Lovable aesthetic with solid `Color.dynamic`, crisp spacing, monospaced/dot-matrix data hierarchy, and ONE accent color. Do NOT use `LinearGradient` unless explicitly requested.
        Always set `ctx.respectScreenScale=true` on DrawContext, handle `small`/`medium`/`large`/`accessory*` via `config.widgetFamily`, wrap `Request` in try/catch with offline fallback, and call `Script.complete()`.
        \(AssistantTools.instructions)
        """
        if let targetFamily {
            prompt += "\nFamily: \(targetFamily.scriptableName)"
            if targetFamily.isLockScreen {
                prompt += "\nLock screen: monochrome, transparent, no private details. accessoryInline 240x28 one short line. accessoryCircular 76x76 center one value with a short label. accessoryRectangular 172x76 up to three lines. Give each a dedicated branch. Provide a widget.url tap fallback."
            }
        }
        let trimmedExtra = extra.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedExtra.isEmpty {
            prompt += "\nPrefs: \(trimmedExtra)"
        }
        if let userHint, !userHint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let smart = smartReferenceHints(for: userHint)
            if !smart.isEmpty {
                prompt += "\n\(smart)"
            }
        }
        prompt += "\nOnly when writing code:"
        if let rawCode = currentCode?.trimmingCharacters(in: .whitespacesAndNewlines), !rawCode.isEmpty {
            let (compressed, hadKit) = tokenSaver ? ScriptableCodeExtractor.compressKit(in: rawCode) : (rawCode, nil)
            if hadKit != nil {
                prompt += "\nKit marker `// [SCRITA_KIT]` provides: T{bg,fg,dim,line,red}, fam, isLock, isSmall, run, fm, qp, load(f,def), save(f,v), canvas(w,h), dotText(s,d,c), big(st,s,d,c), dotBar(v,n,d,on,off), label(st,s,sz,c), header(w,l,r,url), meter(w,n,v,dots,d,shown), newWidget(), menu(t,m,items), show(w)."
                if rawCode.contains("function lockSummary(") {
                    prompt += "\nKit also provides lockSummary(w,title,value,detail,compact,url) for all three lock families. An optional seventh argument (0-100) adds a circular gauge."
                }
                prompt += "\nFor small edits prefer a ```patch block:\n<<<\nexact old lines\n===\nnew lines\n>>>\nFor full rewrites keep `// [SCRITA_KIT]` on line 1 inside ```javascript."
            } else if tokenSaver {
                prompt += "\nFor small edits prefer a ```patch block (<<<\\nold\\n===\\nnew\\n>>>); otherwise return a single ```javascript block."
            } else {
                prompt += "\nReturn a single ```javascript block containing the full script."
            }
            let excerpt = sourceExcerpt(compressed, tokenSaver: tokenSaver)
            if excerpt.contains(omittedSource) {
                prompt += "\nThe middle is omitted. Only patch exact visible lines. Do not rewrite or return the omission marker."
            }
            prompt += "\nCurrent:\n```javascript\n\(excerpt)\n```"
        } else {
            prompt += "\nReturn a single ```javascript block. You may put `// [SCRITA_KIT]` on line 1 to reuse the flat dot-matrix kit."
        }
        return prompt
    }

    public static func errorRepairPrompt(
        code: String,
        errorMessage: String,
        errorLine: Int?,
        family: WidgetFamily,
        recentLogs: [RuntimeLogEntry],
        includeLogs: Bool,
        tokenSaver: Bool = true,
        includeCode: Bool = true
    ) -> String {
        var text = "修复报错（\(family.scriptableName)）："
        if let line = errorLine {
            text += "L\(line) \(errorMessage)"
        } else {
            text += errorMessage
        }
        if includeLogs && !recentLogs.isEmpty {
            let logText = recentLogs.prefix(4).map { "[\($0.level.rawValue)] \($0.message)" }.joined(separator: "\n")
            text += "\n日志:\n\(logText)"
        }
        guard includeCode else { return text }
        let body = tokenSaver ? ScriptableCodeExtractor.compressKit(in: code).compressed : code
        text += "\n```javascript\n\(sourceExcerpt(body, tokenSaver: tokenSaver))\n```"
        return text
    }
}
