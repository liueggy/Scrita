import Foundation

public enum KnowledgeKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case skill
    case document

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .skill: return "Skill"
        case .document: return "知识库"
        }
    }
}

/// Lightweight, offline reusable prompt recipe (Skill) or reference note (local RAG document).
public struct KnowledgeItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var content: String
    public var kind: KnowledgeKind
    public var isEnabled: Bool
    public var tags: [String]
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        content: String,
        kind: KnowledgeKind = .skill,
        isEnabled: Bool = true,
        tags: [String] = [],
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.kind = kind
        self.isEnabled = isEnabled
        self.tags = tags
        self.updatedAt = updatedAt
    }

    public static let builtInSkills: [KnowledgeItem] = [
        KnowledgeItem(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000004101")!,
            title: "Nothing 点阵风规范",
            content: "纯黑 #0B0B0B 或暖白 #F6F3EC 单色底（无渐变）；使用等宽大数字 + 圆点矩阵进度条；全局仅 1 个强调红 #D71921；保留充足留白与 0.75pt 细边框。",
            kind: .skill,
            isEnabled: false,
            tags: ["nothing", "点阵", "极简", "风格", "主题", "dark", "red"]
        ),
        KnowledgeItem(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000004102")!,
            title: "Lovable 暖纸风规范",
            content: "暖米白纸感底色 #F7F4ED，卡片 #FFFFFF，深炭文字 #1C1C1C，次要文字 #6E6A61，边框 #E1DBD0；无渐变，轻阴影与圆角层级清晰。",
            kind: .skill,
            isEnabled: false,
            tags: ["lovable", "暖纸", "纸感", "浅色", "风格", "light", "editorial"]
        ),
        KnowledgeItem(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000004103")!,
            title: "iOS 17 原生交互规范",
            content: "优先使用 addButton(title, {id})、addToggle(title, isOn, {id})、addRefreshButton(title) 与 stack.setAction(title, {id})；同时读取 args.widgetAction?.id/isOn 与 args.queryParameters 回退，确保 Scriptable 与 Scrita 双端可点。",
            kind: .skill,
            isEnabled: false,
            tags: ["按钮", "开关", "交互", "打卡", "toggle", "button", "action", "ios17"]
        ),
        KnowledgeItem(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000004104")!,
            title: "锁屏三尺寸精简规范",
            content: "锁屏采用单色透明背景：accessoryInline 仅一行短文本；accessoryCircular 居中展示 1 个核心数值+短标签；accessoryRectangular 最多 3 行；提供 widget.url 点击入口。",
            kind: .skill,
            isEnabled: false,
            tags: ["锁屏", "圆形", "矩形", "行内", "accessory", "lock", "circular", "rectangular", "inline"]
        )
    ]
}

/// Zero-dependency, token-budgeted local keyword/bigram retriever for Skills & Knowledge Base (RAG).
public enum KnowledgeRetriever {
    public static func tokenize(_ text: String) -> [String] {
        let lower = text.lowercased()
        var tokens: [String] = []
        var asciiWord = ""
        var cjkBuffer: [Character] = []

        func flushASCII() {
            if asciiWord.count >= 2 { tokens.append(asciiWord) }
            asciiWord = ""
        }
        func flushCJK() {
            if cjkBuffer.count == 1 {
                tokens.append(String(cjkBuffer[0]))
            } else if cjkBuffer.count >= 2 {
                for i in 0..<(cjkBuffer.count - 1) {
                    tokens.append(String([cjkBuffer[i], cjkBuffer[i + 1]]))
                }
            }
            cjkBuffer.removeAll(keepingCapacity: true)
        }

        for ch in lower {
            if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "_" || ch == ".") {
                flushCJK()
                asciiWord.append(ch)
            } else if ch.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) }) {
                flushASCII()
                cjkBuffer.append(ch)
            } else {
                flushASCII()
                flushCJK()
            }
        }
        flushASCII()
        flushCJK()
        return tokens
    }

    /// Returns enabled Skills (always included if within budget) plus top-matching Knowledge Base documents for `query`.
    public static func retrieve(
        query: String,
        items: [KnowledgeItem],
        maxItems: Int = 3,
        maxTotalChars: Int = 1400
    ) -> [KnowledgeItem] {
        let enabled = items.filter { $0.isEnabled && !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !enabled.isEmpty else { return [] }

        let qTokens = Set(tokenize(query))
        let enabledSkills = enabled.filter { $0.kind == .skill }
        let docs = enabled.filter { $0.kind == .document }

        var scoredDocs: [(item: KnowledgeItem, score: Int)] = []
        if !qTokens.isEmpty {
            for doc in docs {
                let hayTokens = tokenize(doc.title + " " + doc.tags.joined(separator: " ") + " " + String(doc.content.prefix(2000)))
                let tagTokens = Set(tokenize(doc.title + " " + doc.tags.joined(separator: " ")))
                var score = 0
                for t in qTokens {
                    if tagTokens.contains(t) { score += 4 }
                    score += hayTokens.filter { $0 == t }.count
                }
                if score > 0 {
                    scoredDocs.append((doc, score))
                }
            }
            scoredDocs.sort { $0.score > $1.score }
        }

        // Prioritize active Skills first, then highest-scoring local RAG docs.
        var picked: [KnowledgeItem] = []
        var usedChars = 0
        let candidates = enabledSkills + scoredDocs.map(\.item)
        for item in candidates {
            guard picked.count < maxItems else { break }
            let snippetLen = min(item.content.count, 500) + item.title.count + 16
            if !picked.isEmpty && usedChars + snippetLen > maxTotalChars { break }
            picked.append(item)
            usedChars += snippetLen
        }
        return picked
    }

    public static func promptContext(
        for query: String,
        items: [KnowledgeItem],
        maxItems: Int = 3,
        maxTotalChars: Int = 1400
    ) -> String {
        let selected = retrieve(query: query, items: items, maxItems: maxItems, maxTotalChars: maxTotalChars)
        guard !selected.isEmpty else { return "" }
        let lines = selected.map { item -> String in
            let trimmed = String(item.content.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
            return "- [\(item.kind.label)] \(item.title): \(trimmed)"
        }
        return "Active Skills & Local Knowledge (apply strictly if relevant):\n" + lines.joined(separator: "\n")
    }
}
