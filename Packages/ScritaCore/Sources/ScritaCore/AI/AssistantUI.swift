import Foundation

/// The model may suggest a fixed local action. Only a tap dispatches it.
/// Labels, symbols and execution semantics always come from the app.
public enum StudioAction: String, Codable, CaseIterable, Sendable, Identifiable {
    case preview, runApp, matrix, preflight, console, requests, settings, system, code, circular, rectangular, inline, report

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .preview: return "离线预览"
        case .runApp: return "应用运行"
        case .console: return "查看控制台"
        case .matrix: return "对比尺寸"
        case .preflight: return "检查代码"
        case .requests: return "查看请求"
        case .settings: return "运行设置"
        case .system: return "系统接口"
        case .code: return "查看代码"
        case .circular: return "圆形锁屏"
        case .rectangular: return "矩形锁屏"
        case .inline: return "行内锁屏"
        case .report: return "插入检查摘要"
        }
    }

    public var family: WidgetFamily? {
        switch self {
        case .circular: return .accessoryCircular
        case .rectangular: return .accessoryRectangular
        case .inline: return .accessoryInline
        default: return nil
        }
    }
}

public struct AssistantCard: Codable, Equatable, Sendable {
    public let title: String
    public let choices: [String]
    public let multiple: Bool
    public let actions: [StudioAction]
    public let reference: String?

    public var document: ScriptableAPIDocItem? {
        ScriptableAPIDocItem.all.first { $0.id == reference }
    }

    public init(title: String, choices: [String] = [], multiple: Bool = false, actions: [StudioAction] = [], reference: String? = nil) {
        self.title = title
        self.choices = choices
        self.multiple = multiple
        self.actions = actions
        self.reference = reference
    }

    enum CodingKeys: String, CodingKey { case title, choices, multiple, actions, reference }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let title = try c.decode(String.self, forKey: .title).trimmingCharacters(in: .whitespacesAndNewlines)
        let options = try c.decodeIfPresent([String].self, forKey: .choices) ?? []
        let ids = try c.decodeIfPresent([String].self, forKey: .actions) ?? []
        var choices: [String] = []
        var actions: [StudioAction] = []
        for text in options {
            let item = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !item.isEmpty, item.count <= 64, item.rangeOfCharacter(from: .newlines) == nil, !choices.contains(item) else { continue }
            choices.append(item)
        }
        for id in ids {
            guard let action = StudioAction(rawValue: id), !actions.contains(action) else { continue }
            actions.append(action)
        }
        let lookup = try c.decodeIfPresent(String.self, forKey: .reference)
        let reference = ScriptableAPIDocItem.all.first { $0.id == lookup }?.id
        guard !title.isEmpty, title.count <= 80, title.rangeOfCharacter(from: .newlines) == nil,
              choices.count <= 5, actions.count <= 4,
              choices.count >= 2 || !actions.isEmpty || reference != nil else {
            throw DecodingError.dataCorruptedError(forKey: .title, in: c, debugDescription: "Invalid studio card")
        }
        self.init(title: title, choices: choices.count >= 2 ? choices : [],
                  multiple: try c.decodeIfPresent(Bool.self, forKey: .multiple) ?? false, actions: actions, reference: reference)
    }

    public func reply(selected: Set<String>, note: String) -> String? {
        let selectedChoices = choices.filter(selected.contains)
        let extra = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !selectedChoices.isEmpty || !extra.isEmpty else { return nil }
        let answer = (multiple ? selectedChoices : Array(selectedChoices.prefix(1))) + (extra.isEmpty ? [] : [extra])
        return "关于「\(title)」，我的选择是" + answer.joined(separator: "、") + "。请按此方向继续。"
    }

    public static let lockLayout = AssistantCard(
        title: "想把信息放在哪里？", choices: ["圆形 · 一个关键值", "矩形 · 数值和详情", "行内 · 一句话"],
        actions: [.circular, .rectangular, .inline], reference: "lock-screen"
    )

    public static let previewSettings = AssistantCard(
        title: "还想开启哪些功能？", choices: ["深色壁纸", "组件交互", "脚本表单"], multiple: true
    )

    public static let direction = AssistantCard(
        title: "接下来想改进哪些方面？", choices: ["优化锁屏信息层级", "添加点击与开关", "接入真实数据", "完善离线回退"],
        multiple: true, actions: [.matrix, .preflight, .settings]
    )
}

public enum AssistantEmbedKind: String, Codable, Equatable, Sendable {
    case mermaid
    case html
}

public struct AssistantEmbed: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let kind: AssistantEmbedKind
    public let source: String

    public init(id: String? = nil, kind: AssistantEmbedKind, source: String) {
        self.kind = kind
        self.source = source
        self.id = id ?? "\(kind.rawValue)-\(abs(source.hashValue))"
    }
}

/// Parse once per stream update. Code, prose, UI cards, and rich embeds have separate paths.
/// Only a fence on a line of its own can close the current block.
public struct AssistantReply: Sendable {
    public let body: String
    public let card: AssistantCard?
    public let embeds: [AssistantEmbed]
    public let hasCardFence: Bool
    public let hasOpenFence: Bool
    private let hasOpenEdit: Bool
    public let stream: StreamingContentSummary
    let scripts: [String]
    let patches: [String]

    // Only the existing three-backtick protocols can deliver an edit or a card.
    // Other fenced examples belong to the Markdown stream. In particular, a JS
    // sample nested inside a four-backtick document must never become an edit.
    private struct Fence {
        let marker: Character
        let count: Int
        let kind: String

        init?(_ line: String) {
            guard let first = line.first, first == "`" || first == "~" else { return nil }
            let width = line.prefix { $0 == first }.count
            guard width >= 3 else { return nil }
            let info = line.dropFirst(width).trimmingCharacters(in: .whitespaces)
            guard first != "`" || !info.contains("`") else { return nil }
            marker = first
            count = width
            kind = first == "`" && width == 3 ? info.lowercased() : "example"
        }

        var isCard: Bool { kind == "scrita-ui" }
        var isEmbed: Bool { kind == "mermaid" || kind == "html" }
        var isEdit: Bool { kind == "js" || kind == "javascript" || kind == "patch" || kind.isEmpty }

        func closes(_ line: String) -> Bool {
            guard line.first == marker, line.allSatisfy({ $0 == marker }) else { return false }
            // A longer fence is legal for display examples, but cannot
            // authorize an ambiguous tool card or a project edit.
            return isCard || isEmbed || isEdit ? line.count == count : line.count >= count
        }
    }

    public init(_ raw: String) {
        var output: [String] = []
        var prose: [String] = []
        var payload: [String] = []
        var scripts: [String] = []
        var patches: [String] = []
        var embeds: [AssistantEmbed] = []
        var fence: Fence?
        var found = false
        var decoded: AssistantCard?
        var lines = 0
        var sawFence = false
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        let chunks = normalized.components(separatedBy: "\n")
        for (index, line) in chunks.enumerated() {
            let tag = line.trimmingCharacters(in: .whitespaces)
            if let block = fence {
                if !block.isCard && !block.isEmbed {
                    output.append(line)
                    if !block.isEdit { prose.append(line) }
                }
                guard block.closes(tag) else {
                    if block.isCard || block.isEmbed || block.isEdit { payload.append(line) }
                    continue
                }
                let text = payload.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if block.isCard {
                    if decoded == nil && text.utf8.count <= 8192 {
                        decoded = try? JSONDecoder().decode(AssistantCard.self, from: Data(text.utf8))
                    }
                } else if block.isEmbed {
                    if !text.isEmpty && text.utf8.count <= 16_384, embeds.count < 3 {
                        let embedKind: AssistantEmbedKind = (block.kind == "mermaid") ? .mermaid : .html
                        embeds.append(AssistantEmbed(kind: embedKind, source: text))
                    }
                } else if block.isEdit {
                    lines += payload.count + 1
                    if block.kind == "patch" { patches.append(text) }
                    if block.kind == "javascript" || block.kind == "js" || (block.kind.isEmpty && Self.looksLikeScript(text)) {
                        scripts.append(text)
                    }
                }
                fence = nil
                payload.removeAll(keepingCapacity: true)
            } else if let opened = Fence(tag) {
                sawFence = true
                fence = opened
                if opened.isCard { found = true }
                if !opened.isCard && !opened.isEmbed {
                    output.append(line)
                    // A partial language tag can still turn into scrita-ui,
                    // mermaid, html, javascript or patch on the next SSE event.
                    if !opened.isEdit && index + 1 < chunks.count { prose.append(line) }
                }
            } else {
                output.append(line)
                prose.append(line)
            }
        }

        let body = output.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if fence?.isEdit == true { lines += max(1, payload.count) }
        if !sawFence && !body.contains("```") && Self.looksLikeScript(body) { scripts.append(body) }
        self.body = body
        self.card = decoded
        self.embeds = embeds
        self.hasCardFence = found
        self.hasOpenFence = fence != nil
        self.hasOpenEdit = fence?.isEdit == true
        self.scripts = scripts
        self.patches = patches
        self.stream = StreamingContentSummary(
            proseText: prose.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines),
            codeLineCount: lines > 0 ? lines : nil,
            isCodeFenceClosed: lines > 0 && fence?.isEdit != true
        )
    }

    private static func looksLikeScript(_ text: String) -> Bool {
        guard text.contains("Script.setWidget(") || text.contains("Widget.preview("),
              text.contains("new ListWidget(") else { return false }
        return text.range(of: #"^\s*(?://[^\n]*\n\s*)*(?:const|let|var)\s+"#, options: .regularExpression) != nil
    }

    public func applying(to code: String) -> (code: String, mode: String)? {
        // Never guess which change to apply if the model offered multiple examples.
        guard !hasOpenFence, scripts.count + patches.count == 1,
              !body.contains(ScriptablePromptBuilder.omittedSource) else { return nil }
        if let patch = patches.first {
            guard let updated = ScriptableCodeExtractor.applyPatchBody(patch, to: code) else { return nil }
            return (updated, "patch")
        }
        guard let script = scripts.first, !script.isEmpty else { return nil }
        // An API example is often a few lines of JavaScript. Do not treat
        // these snippets as a replacement for the whole project.
        let terminator = #"(?m)^[\t ]*(?!//).*?(?:Script\s*\.\s*(?:setWidget|complete)|Widget\s*\.\s*preview|\.present(?:Accessory(?:Circular|Rectangular|Inline)|Small|Medium|Large)|await\s+show)\s*\("#
        guard script.range(of: terminator, options: .regularExpression) != nil else { return nil }
        return (ScriptableCodeExtractor.rehydrateKit(in: script, preservingFrom: code), "full")
    }

    public func displayText(applied: Bool) -> String {
        var text = body
        if applied {
            text = body.contains("```") ? stream.proseText : ""
        } else if hasOpenEdit || !patches.isEmpty {
            text = stream.proseText + "\n无法确定完整修改，已保留原代码。"
        } else if !scripts.isEmpty {
            text += "\n以上代码仅供参考，未替换当前组件。"
        }
        if hasCardFence && card == nil { text += "\n选项未能解析，请直接输入你的想法。" }
        if !text.isEmpty { return text.trimmingCharacters(in: .whitespacesAndNewlines) }
        if applied { return "代码已更新。" }
        if !embeds.isEmpty { return "已生成可视化预览。" }
        return card?.title ?? "模型未返回可用内容，请重试。"
    }
}

public enum AssistantTools {
    public static var instructions: String {
        let actions = StudioAction.allCases.map { "\($0.rawValue)=\($0.label)" }.joined(separator: ",")
        return """
        Scrita supports runsInApp Alert (secure/text fields, cancel=-1), widgetAction.id/isOn, scriptable:///run links, temporary Keychain/FileManager, HTTPS Request (JSON/string/image, headers, statusCode, same-origin cookies), Safari.openInApp/WebView.loadURL (isolated cookies, no web JS). Automatic preview is offline. Only users can enable network, open pages, submit credentials or execute actions. Never ask for secrets in chat. Do not claim an operation succeeded without its actual result. For login or form scripts, suggest settings and runApp. These require a user tap. For a code example use a fenced example block; javascript and patch blocks are project edits.
        iOS: Device has live non-identifying status on enabled manual runs. CalendarEvent, Reminder, Location, Pasteboard, Notification and HapticFeedback.light() require user-enabled interfaces, config.runsInApp, dialogs and one-time approval in Scrita. Suggest system and runApp buttons. Use try/catch for denial. Keep personal reads offline, never log, store or transmit the data. The assistant can suggest code or open settings only by user tap. It cannot grant access or read private results.
        Reply in concise Chinese. For questions answer directly. When direction is ambiguous, ask ONE question via a scrita-ui fenced JSON block and wait without changing code. For concrete edits provide code immediately; optionally append a single card with relevant next steps. When explaining widget architecture or layout flows, you may optionally include a fenced `mermaid` flowchart or a compact sandboxed `html` preview card (no external scripts/URLs). Scrita supports both `Script.setWidget(w)` and `Widget.preview(w)`. Card format:
        ```scrita-ui
        {"title":"想保留哪些信息？","choices":["实时数值","变化趋势","更新时间"],"multiple":true,"actions":["matrix","preflight"]}
        ```
        Optional "reference" looks up one local API doc and displays it in the card. IDs: \(ScriptableAPIDocItem.all.map(\.id).joined(separator: ",")). Its snippet will be available on the next turn.
        choices: 2-5 short strings or omit. actions: 0-4 IDs from \(actions). Buttons are suggestions. Follow the user's confirmed choices.
        """
    }

    /// Strictly numeric/request-state context. Excludes URLs, messages, form values,
    /// arguments, bodies, keys, file contents and free-form exception text.
    public static func summary(family: WidgetFamily, diagnostics: [ScriptableDiagnostic],
                               result: RuntimeExecutionResult?, statuses: [Int],
                               network: Bool, dialogs: Bool, interactions: Bool) -> String {
        let issues = diagnostics.filter { $0.severity != .pass }.prefix(5).map { issue in
            let known = #"^(?:lock-(?:empty|density|overflow|no-action)|output-missing|no-inapp-preview|complete-missing|drawctx-blurry|net-unwrapped|drawctx-oversize-[0-9]+|dom-(?:document\.|window\.|localStorage|XMLHttpRequest|fetch\()-[0-9]+)$"#
            let id = issue.id.range(of: known, options: .regularExpression) == nil ? issue.severity.rawValue : issue.id
            return id + (issue.line.map { "@L\($0)" } ?? "")
        }
        let state = result.map {
            $0.errorMessage == nil ? "\($0.widget?.nodeCount ?? 0) 节点 · \($0.durationMs)ms" : "出错" + ($0.errorLine.map { " L\($0)" } ?? "")
        } ?? "未运行"
        let status = statuses.suffix(5).map { $0 == 0 ? "未完成" : String($0) }
        return [
            "尺寸 \(family.rawValue) · 最近预览 \(state)",
            "预检 " + (issues.isEmpty ? "通过" : issues.joined(separator: ", ")),
            "请求 " + (status.isEmpty ? "无" : status.joined(separator: ", ")),
            "手动联网 \(network ? "开" : "关") · 表单 \(dialogs ? "开" : "关") · 交互 \(interactions ? "开" : "关")"
        ].joined(separator: "\n")
    }
}
