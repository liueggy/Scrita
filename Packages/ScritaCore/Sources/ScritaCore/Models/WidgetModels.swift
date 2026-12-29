import Foundation

public enum WidgetFamily: String, CaseIterable, Codable, Sendable, Identifiable {
    case small
    case medium
    case large
    case accessoryCircular
    case accessoryRectangular
    case accessoryInline

    public var id: String { rawValue }

    public var shortLabel: String {
        switch self {
        case .small: return "S"
        case .medium: return "M"
        case .large: return "L"
        case .accessoryCircular: return "圆"
        case .accessoryRectangular: return "矩"
        case .accessoryInline: return "行"
        }
    }

    public var displayName: String {
        switch self {
        case .small: return "Small"
        case .medium: return "Medium"
        case .large: return "Large"
        case .accessoryCircular: return "锁屏圆形"
        case .accessoryRectangular: return "锁屏矩形"
        case .accessoryInline: return "锁屏行内"
        }
    }

    /// Approximate iPhone Home/Lock Screen preview size in points.
    public var previewSize: (width: Double, height: Double) {
        switch self {
        case .small: return (155, 155)
        case .medium: return (329, 155)
        case .large: return (329, 345)
        case .accessoryCircular: return (76, 76)
        case .accessoryRectangular: return (172, 76)
        case .accessoryInline: return (240, 28)
        }
    }

    /// Scriptable `config.widgetFamily` value.
    public var scriptableName: String { rawValue }

    public var isLockScreen: Bool {
        switch self {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline:
            return true
        case .small, .medium, .large:
            return false
        }
    }

    public static var primaryStageChoices: [WidgetFamily] {
        [.small, .medium, .large, .accessoryRectangular]
    }

    public static var lockScreenChoices: [WidgetFamily] {
        [.accessoryRectangular, .accessoryCircular, .accessoryInline]
    }
}

public enum WidgetFinish: String, CaseIterable, Codable, Sendable, Identifiable {
    case standard
    case tinted
    case clear

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .standard: return "标准"
        case .tinted: return "着墨"
        case .clear: return "通透"
        }
    }

    public var next: WidgetFinish {
        switch self {
        case .standard: return .tinted
        case .tinted: return .clear
        case .clear: return .standard
        }
    }
}

public enum WidgetWallpaper: String, CaseIterable, Codable, Sendable, Identifiable {
    case sunset
    case aurora
    case indigo
    case ocean
    case obsidian
    case minimal

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .sunset: return "米石"
        case .aurora: return "深苔"
        case .indigo: return "石墨"
        case .ocean: return "纯白"
        case .obsidian: return "暗黑"
        case .minimal: return "暖纸"
        }
    }

    public var next: WidgetWallpaper {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .minimal }
        return all[(idx + 1) % all.count]
    }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = WidgetWallpaper(rawValue: raw) ?? .minimal
    }
}

public enum SnapshotSource: String, Codable, Sendable {
    case aiGenerated = "AI 生成"
    case aiFix = "AI 修复"
    case manualEdit = "编辑"
    case template = "模板"
}

public struct WidgetSnapshot: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var version: Int
    public var source: SnapshotSource
    public var note: String
    public var code: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        version: Int,
        source: SnapshotSource,
        note: String,
        code: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.version = version
        self.source = source
        self.note = note
        self.code = code
        self.createdAt = createdAt
    }
}

public enum ChatRole: String, Codable, Sendable {
    case user
    case assistant
}

public struct ChatMessage: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var card: AssistantCard?
    public var embeds: [AssistantEmbed]?
    public var toolLabels: [String]?
    public var role: ChatRole
    public var text: String
    public var imageDataBase64: String?
    public var snapshotVersion: Int?
    public var baseSnapshotVersion: Int?
    public var diffSummary: String?
    public var tokenSummary: String?
    public var reasoningText: String?
    public var reasoningDurationSeconds: Int?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        role: ChatRole,
        text: String,
        imageDataBase64: String? = nil,
        snapshotVersion: Int? = nil,
        baseSnapshotVersion: Int? = nil,
        diffSummary: String? = nil,
        tokenSummary: String? = nil,
        reasoningText: String? = nil,
        reasoningDurationSeconds: Int? = nil,
        embeds: [AssistantEmbed]? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.imageDataBase64 = imageDataBase64
        self.snapshotVersion = snapshotVersion
        self.baseSnapshotVersion = baseSnapshotVersion
        self.diffSummary = diffSummary
        self.tokenSummary = tokenSummary
        self.reasoningText = reasoningText
        self.reasoningDurationSeconds = reasoningDurationSeconds
        self.embeds = embeds
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, card, embeds, toolLabels, role, text, imageDataBase64, snapshotVersion, baseSnapshotVersion, diffSummary, tokenSummary, reasoningText, reasoningDurationSeconds, createdAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.card = try? c.decode(AssistantCard.self, forKey: .card)
        self.embeds = try? c.decode([AssistantEmbed].self, forKey: .embeds)
        self.toolLabels = try? c.decode([String].self, forKey: .toolLabels)
        self.role = try c.decode(ChatRole.self, forKey: .role)
        self.text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        self.imageDataBase64 = try c.decodeIfPresent(String.self, forKey: .imageDataBase64)
        self.snapshotVersion = try c.decodeIfPresent(Int.self, forKey: .snapshotVersion)
        self.baseSnapshotVersion = try c.decodeIfPresent(Int.self, forKey: .baseSnapshotVersion)
        self.diffSummary = try c.decodeIfPresent(String.self, forKey: .diffSummary)
        self.tokenSummary = try c.decodeIfPresent(String.self, forKey: .tokenSummary)
        self.reasoningText = try c.decodeIfPresent(String.self, forKey: .reasoningText)
        self.reasoningDurationSeconds = try c.decodeIfPresent(Int.self, forKey: .reasoningDurationSeconds)
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }
}

public struct WidgetProject: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var category: String
    public var code: String
    public var widgetParameter: String
    public var preferredFamily: WidgetFamily
    public var supportedFamilies: [WidgetFamily]
    public var versions: [WidgetSnapshot]
    public var messages: [ChatMessage]
    public var isPinned: Bool
    public var lastRenderMs: Int?
    public var updatedAt: Date

    public var currentVersion: Int {
        versions.map(\.version).max() ?? 1
    }

    public init(
        id: UUID = UUID(),
        name: String,
        category: String = "桌面",
        code: String,
        widgetParameter: String = "",
        preferredFamily: WidgetFamily = .medium,
        supportedFamilies: [WidgetFamily] = [.small, .medium, .large],
        versions: [WidgetSnapshot] = [],
        messages: [ChatMessage] = [],
        isPinned: Bool = false,
        lastRenderMs: Int? = nil,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.code = code
        self.widgetParameter = widgetParameter
        self.preferredFamily = preferredFamily
        self.supportedFamilies = supportedFamilies
        self.versions = versions.isEmpty
            ? [WidgetSnapshot(version: 1, source: .template, note: "初始版本", code: code, createdAt: updatedAt)]
            : versions
        self.messages = messages
        self.isPinned = isPinned
        self.lastRenderMs = lastRenderMs
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, category, code, widgetParameter, preferredFamily, supportedFamilies, versions, messages, isPinned, lastRenderMs, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let now = Date()
        let decodedCode = try c.decodeIfPresent(String.self, forKey: .code) ?? ""
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? "未命名组件"
        self.category = try c.decodeIfPresent(String.self, forKey: .category) ?? "桌面"
        self.code = decodedCode
        self.widgetParameter = try c.decodeIfPresent(String.self, forKey: .widgetParameter) ?? ""
        self.preferredFamily = try c.decodeIfPresent(WidgetFamily.self, forKey: .preferredFamily) ?? .medium
        self.supportedFamilies = try c.decodeIfPresent([WidgetFamily].self, forKey: .supportedFamilies) ?? [.small, .medium, .large]
        let decodedVersions = try c.decodeIfPresent([WidgetSnapshot].self, forKey: .versions) ?? []
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? now
        self.versions = decodedVersions.isEmpty
            ? [WidgetSnapshot(version: 1, source: .template, note: "初始版本", code: decodedCode, createdAt: self.updatedAt)]
            : decodedVersions
        self.messages = try c.decodeIfPresent([ChatMessage].self, forKey: .messages) ?? []
        self.isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        self.lastRenderMs = try c.decodeIfPresent(Int.self, forKey: .lastRenderMs)
    }
}
