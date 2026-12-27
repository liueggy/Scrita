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
        AccentPreset(id: "coral", name: "珊瑚", lightHex: "#EA583C", darkHex: "#FF7452"),
        AccentPreset(id: "indigo", name: "靛蓝", lightHex: "#4F46E5", darkHex: "#6366F1"),
        AccentPreset(id: "blue", name: "系统蓝", lightHex: "#007AFF", darkHex: "#0A84FF"),
        AccentPreset(id: "emerald", name: "翡翠", lightHex: "#059669", darkHex: "#30D158"),
        AccentPreset(id: "violet", name: "极光紫", lightHex: "#7C3AED", darkHex: "#A78BFA"),
        AccentPreset(id: "amber", name: "琥珀", lightHex: "#D97706", darkHex: "#FBBF24"),
        AccentPreset(id: "rose", name: "玫瑰", lightHex: "#E11D48", darkHex: "#FB7185")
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
    public var accentPresetId: String
    public var customAccentHex: String
    public var appearance: AppearancePreference
    public var temperature: Double
    public var reasoningEffort: ReasoningEffort
    public var autoExpandReasoning: Bool
    public var streamSSE: Bool
    public var autoAttachLogsOnFix: Bool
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

    public init(
        accentPresetId: String = "coral",
        customAccentHex: String = "#EA583C",
        appearance: AppearancePreference = .system,
        temperature: Double = 0.4,
        reasoningEffort: ReasoningEffort = .auto,
        autoExpandReasoning: Bool = false,
        streamSSE: Bool = true,
        autoAttachLogsOnFix: Bool = true,
        systemPromptExtra: String = "偏好多色对角渐变背景与半透明分层卡片；DrawContext 开启高清渲染；支持点击交互与 Scriptable 应用内直接运行预览。",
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
        exportFilenameMode: ExportFilenameMode = .original
    ) {
        self.accentPresetId = accentPresetId
        self.customAccentHex = customAccentHex
        self.appearance = appearance
        self.temperature = temperature
        self.reasoningEffort = reasoningEffort
        self.autoExpandReasoning = autoExpandReasoning
        self.streamSSE = streamSSE
        self.autoAttachLogsOnFix = autoAttachLogsOnFix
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
    }

    private enum CodingKeys: String, CodingKey {
        case accentPresetId
        case customAccentHex
        case appearance
        case temperature
        case reasoningEffort
        case autoExpandReasoning
        case streamSSE
        case autoAttachLogsOnFix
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
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        self.accentPresetId = try c.decodeIfPresent(String.self, forKey: .accentPresetId) ?? d.accentPresetId
        self.customAccentHex = try c.decodeIfPresent(String.self, forKey: .customAccentHex) ?? d.customAccentHex
        self.appearance = try c.decodeIfPresent(AppearancePreference.self, forKey: .appearance) ?? d.appearance
        self.temperature = try c.decodeIfPresent(Double.self, forKey: .temperature) ?? d.temperature
        self.reasoningEffort = try c.decodeIfPresent(ReasoningEffort.self, forKey: .reasoningEffort) ?? d.reasoningEffort
        self.autoExpandReasoning = try c.decodeIfPresent(Bool.self, forKey: .autoExpandReasoning) ?? d.autoExpandReasoning
        self.streamSSE = try c.decodeIfPresent(Bool.self, forKey: .streamSSE) ?? d.streamSSE
        self.autoAttachLogsOnFix = try c.decodeIfPresent(Bool.self, forKey: .autoAttachLogsOnFix) ?? d.autoAttachLogsOnFix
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
    }

    public func resolvedAccentHex(isDark: Bool) -> String {
        if accentPresetId == "custom" {
            return customAccentHex
        }
        let preset = AccentPreset.all.first(where: { $0.id == accentPresetId }) ?? AccentPreset.all[0]
        return preset.hex(isDark: isDark)
    }

    public var accentDisplayName: String {
        if accentPresetId == "custom" {
            return customAccentHex.uppercased()
        }
        return AccentPreset.all.first(where: { $0.id == accentPresetId })?.name ?? "珊瑚"
    }
}
