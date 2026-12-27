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
    public var streamSSE: Bool
    public var autoAttachLogsOnFix: Bool
    public var systemPromptExtra: String
    public var editorFontSize: Int
    public var editorWordWrap: Bool
    public var highContrastCode: Bool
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
        streamSSE: Bool = true,
        autoAttachLogsOnFix: Bool = true,
        systemPromptExtra: String = "偏好多色对角渐变背景与半透明分层卡片；DrawContext 开启高清渲染；支持点击交互与 Scriptable 应用内直接运行预览。",
        editorFontSize: Int = 13,
        editorWordWrap: Bool = false,
        highContrastCode: Bool = false,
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
        self.streamSSE = streamSSE
        self.autoAttachLogsOnFix = autoAttachLogsOnFix
        self.systemPromptExtra = systemPromptExtra
        self.editorFontSize = editorFontSize
        self.editorWordWrap = editorWordWrap
        self.highContrastCode = highContrastCode
        self.defaultPreviewFamily = defaultPreviewFamily
        self.allowLiveNetwork = allowLiveNetwork
        self.scriptTimeoutSeconds = scriptTimeoutSeconds
        self.autoSnapshot = autoSnapshot
        self.jumpMode = jumpMode
        self.exportFilenameMode = exportFilenameMode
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
