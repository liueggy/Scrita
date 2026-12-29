import Foundation

public struct AccentPreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let lightHex: String
    public let darkHex: String

    public func hex(isDark: Bool) -> String {
        isDark ? darkHex : lightHex
    }

    public static let all: [AccentPreset] = [
        AccentPreset(id: "system-blue", name: "系统蓝", lightHex: "#007AFF", darkHex: "#0A84FF"),
        AccentPreset(id: "nothing-red", name: "Nothing 红", lightHex: "#D71921", darkHex: "#FF3B30"),
        AccentPreset(id: "ink", name: "炭墨", lightHex: "#1C1C1C", darkHex: "#F2F0E8"),
        AccentPreset(id: "terracotta", name: "赤陶", lightHex: "#C2410C", darkHex: "#FB923C"),
        AccentPreset(id: "moss", name: "苔绿", lightHex: "#15803D", darkHex: "#4ADE80"),
        AccentPreset(id: "amber", name: "琥珀", lightHex: "#B45309", darkHex: "#FBBF24")
    ]
}

public enum AppearancePreference: String, CaseIterable, Codable, Sendable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .system: return "跟随"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
}

public enum ReasoningEffort: String, CaseIterable, Codable, Sendable, Identifiable {
    case auto
    case none
    case low
    case medium
    case high
    case max

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .auto: return "默认"
        case .none: return "关闭"
        case .low: return "低"
        case .medium: return "中"
        case .high: return "高"
        case .max: return "极高"
        }
    }

    public var menuTitle: String {
        switch self {
        case .auto: return "默认（跟随模型）"
        case .none: return "关闭思考"
        case .low: return "低（快速）"
        case .medium: return "中（均衡）"
        case .high: return "高（深度）"
        case .max: return "极高（Max）"
        }
    }

    public var shortBadge: String? {
        switch self {
        case .auto: return nil
        case .none: return "关"
        case .low: return "低"
        case .medium: return "中"
        case .high: return "高"
        case .max: return "Max"
        }
    }
}

public enum ScriptableJumpMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case add
    case run
    case open

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .add: return "新建并粘贴"
        case .run: return "运行同名"
        case .open: return "打开同名"
        }
    }
}

public enum ExportFilenameMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case original
    case slug

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .original: return "中文"
        case .slug: return "Slug"
        }
    }
}

/// Persistent app configuration.
/// Note: Liquid Glass vs Classic material is strictly determined by the host iOS version
/// (`#available(iOS 26.0, *)`), never by an in-app preference.
public struct AppSettings: Codable, Equatable, Sendable {
    public var studio = StudioPreferences()
    public var accentPresetId: String
    public var customAccentHex: String
    public var appearance: AppearancePreference
    public var temperature: Double
    public var reasoningEffort: ReasoningEffort
    public var autoExpandReasoning: Bool
    public var streamSSE: Bool
    public var autoAttachLogsOnFix: Bool
    public var tokenSaverMode: Bool
    public var systemPromptExtra: String
    public var editorFontSize: Int
    public var editorWordWrap: Bool
    public var highContrastCode: Bool
    public var autoPreviewOnEdit: Bool
    public var enableHaptics: Bool
    public var defaultPreviewFamily: WidgetFamily
    public var allowLiveNetwork: Bool
    public var scriptTimeoutSeconds: Int
    public var autoSnapshot: Bool
    public var jumpMode: ScriptableJumpMode
    public var exportFilenameMode: ExportFilenameMode
    public var knowledgeItems: [KnowledgeItem]

    public init(
        accentPresetId: String = "system-blue",
        customAccentHex: String = "#007AFF",
        appearance: AppearancePreference = .system,
        temperature: Double = 0.4,
        reasoningEffort: ReasoningEffort = .auto,
        autoExpandReasoning: Bool = false,
        streamSSE: Bool = true,
        autoAttachLogsOnFix: Bool = true,
        tokenSaverMode: Bool = true,
        systemPromptExtra: String = "偏好像 Nothing / Lovable 的纯色极简排版，避免渐变色；使用清晰留白与点阵/等宽数据层级；DrawContext 开启高清渲染；支持点击交互与 Scriptable 应用内运行预览。",
        editorFontSize: Int = 13,
        editorWordWrap: Bool = false,
        highContrastCode: Bool = false,
        autoPreviewOnEdit: Bool = true,
        enableHaptics: Bool = true,
        defaultPreviewFamily: WidgetFamily = .medium,
        allowLiveNetwork: Bool = true,
        scriptTimeoutSeconds: Int = 10,
        autoSnapshot: Bool = true,
        jumpMode: ScriptableJumpMode = .add,
        exportFilenameMode: ExportFilenameMode = .original,
        knowledgeItems: [KnowledgeItem] = KnowledgeItem.builtInSkills
    ) {
        self.accentPresetId = accentPresetId
        self.customAccentHex = customAccentHex
        self.appearance = appearance
        self.temperature = temperature
        self.reasoningEffort = reasoningEffort
        self.autoExpandReasoning = autoExpandReasoning
        self.streamSSE = streamSSE
        self.autoAttachLogsOnFix = autoAttachLogsOnFix
        self.tokenSaverMode = tokenSaverMode
        self.systemPromptExtra = systemPromptExtra
        self.editorFontSize = editorFontSize
        self.editorWordWrap = editorWordWrap
        self.highContrastCode = highContrastCode
        self.autoPreviewOnEdit = autoPreviewOnEdit
        self.enableHaptics = enableHaptics
        self.defaultPreviewFamily = defaultPreviewFamily
        self.allowLiveNetwork = allowLiveNetwork
        self.scriptTimeoutSeconds = scriptTimeoutSeconds
        self.autoSnapshot = autoSnapshot
        self.jumpMode = jumpMode
        self.exportFilenameMode = exportFilenameMode
        self.knowledgeItems = knowledgeItems
    }

    private enum CodingKeys: String, CodingKey {
        case studio
        case accentPresetId
        case customAccentHex
        case appearance
        case temperature
        case reasoningEffort
        case autoExpandReasoning
        case streamSSE
        case autoAttachLogsOnFix
        case tokenSaverMode
        case systemPromptExtra
        case editorFontSize
        case editorWordWrap
        case highContrastCode
        case autoPreviewOnEdit
        case enableHaptics
        case defaultPreviewFamily
        case allowLiveNetwork
        case scriptTimeoutSeconds
        case autoSnapshot
        case jumpMode
        case exportFilenameMode
        case knowledgeItems
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        self.studio = try c.decodeIfPresent(StudioPreferences.self, forKey: .studio) ?? d.studio
        self.accentPresetId = try c.decodeIfPresent(String.self, forKey: .accentPresetId) ?? d.accentPresetId
        self.customAccentHex = try c.decodeIfPresent(String.self, forKey: .customAccentHex) ?? d.customAccentHex
        self.appearance = try c.decodeIfPresent(AppearancePreference.self, forKey: .appearance) ?? d.appearance
        self.temperature = try c.decodeIfPresent(Double.self, forKey: .temperature) ?? d.temperature
        self.reasoningEffort = try c.decodeIfPresent(ReasoningEffort.self, forKey: .reasoningEffort) ?? d.reasoningEffort
        self.autoExpandReasoning = try c.decodeIfPresent(Bool.self, forKey: .autoExpandReasoning) ?? d.autoExpandReasoning
        self.streamSSE = try c.decodeIfPresent(Bool.self, forKey: .streamSSE) ?? d.streamSSE
        self.autoAttachLogsOnFix = try c.decodeIfPresent(Bool.self, forKey: .autoAttachLogsOnFix) ?? d.autoAttachLogsOnFix
        self.tokenSaverMode = try c.decodeIfPresent(Bool.self, forKey: .tokenSaverMode) ?? d.tokenSaverMode
        self.systemPromptExtra = try c.decodeIfPresent(String.self, forKey: .systemPromptExtra) ?? d.systemPromptExtra
        self.editorFontSize = try c.decodeIfPresent(Int.self, forKey: .editorFontSize) ?? d.editorFontSize
        self.editorWordWrap = try c.decodeIfPresent(Bool.self, forKey: .editorWordWrap) ?? d.editorWordWrap
        self.highContrastCode = try c.decodeIfPresent(Bool.self, forKey: .highContrastCode) ?? d.highContrastCode
        self.autoPreviewOnEdit = try c.decodeIfPresent(Bool.self, forKey: .autoPreviewOnEdit) ?? d.autoPreviewOnEdit
        self.enableHaptics = try c.decodeIfPresent(Bool.self, forKey: .enableHaptics) ?? d.enableHaptics
        self.defaultPreviewFamily = try c.decodeIfPresent(WidgetFamily.self, forKey: .defaultPreviewFamily) ?? d.defaultPreviewFamily
        self.allowLiveNetwork = try c.decodeIfPresent(Bool.self, forKey: .allowLiveNetwork) ?? d.allowLiveNetwork
        self.scriptTimeoutSeconds = try c.decodeIfPresent(Int.self, forKey: .scriptTimeoutSeconds) ?? d.scriptTimeoutSeconds
        self.autoSnapshot = try c.decodeIfPresent(Bool.self, forKey: .autoSnapshot) ?? d.autoSnapshot
        self.jumpMode = try c.decodeIfPresent(ScriptableJumpMode.self, forKey: .jumpMode) ?? d.jumpMode
        self.exportFilenameMode = try c.decodeIfPresent(ExportFilenameMode.self, forKey: .exportFilenameMode) ?? d.exportFilenameMode
        self.knowledgeItems = try c.decodeIfPresent([KnowledgeItem].self, forKey: .knowledgeItems) ?? d.knowledgeItems
    }

    public func resolvedAccentHex(isDark: Bool) -> String {
        if accentPresetId == "custom" {
            return customAccentHex
        }
        if accentPresetId == "coral" {
            return isDark ? "#FF7452" : "#EA583C"
        }
        let preset = AccentPreset.all.first(where: { $0.id == accentPresetId }) ?? AccentPreset.all[0]
        return preset.hex(isDark: isDark)
    }

    public var accentDisplayName: String {
        if accentPresetId == "custom" {
            return customAccentHex.uppercased()
        }
        if accentPresetId == "coral" {
            return "珊瑚"
        }
        return AccentPreset.all.first(where: { $0.id == accentPresetId })?.name ?? "Nothing 红"
    }
}
