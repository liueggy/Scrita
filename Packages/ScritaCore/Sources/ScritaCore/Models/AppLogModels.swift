import Foundation

public enum AppLogCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case ai
    case runtime
    case export
    case system

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .ai: return "AI 请求"
        case .runtime: return "脚本引擎"
        case .export: return "导出跳转"
        case .system: return "系统"
        }
    }

    public var symbolName: String {
        switch self {
        case .ai: return "sparkles"
        case .runtime: return "terminal"
        case .export: return "arrow.up.right.square"
        case .system: return "gearshape"
        }
    }
}

public enum AppLogLevel: String, Codable, CaseIterable, Sendable, Identifiable {
    case info
    case network
    case warning
    case error

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .info: return "信息"
        case .network: return "网络"
        case .warning: return "警告"
        case .error: return "错误"
        }
    }
}

public struct AppLogEntry: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var timestamp: Date
    public var category: AppLogCategory
    public var level: AppLogLevel
    public var title: String
    public var detail: String?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        category: AppLogCategory,
        level: AppLogLevel,
        title: String,
        detail: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.category = category
        self.level = level
        self.title = title
        self.detail = detail
    }
}

public enum AIKeySanitizer {
    /// Strips whitespace, newlines, control characters, zero-width chars, and any accidental `"Bearer "` prefix.
    public static func cleanKey(_ raw: String) -> String {
        let zeroWidthScalars = Set<UInt32>([0x200B, 0x200C, 0x200D, 0xFEFF])
        let filteredScalars = raw.unicodeScalars.filter { scalar in
            if CharacterSet.whitespacesAndNewlines.contains(scalar) { return false }
            if CharacterSet.controlCharacters.contains(scalar) { return false }
            if zeroWidthScalars.contains(scalar.value) { return false }
            return true
        }
        var result = String(String.UnicodeScalarView(filteredScalars))
        if result.lowercased().hasPrefix("bearer") {
            let trimmedRaw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedRaw.lowercased().hasPrefix("bearer ") {
                let afterPrefix = String(trimmedRaw.dropFirst(7))
                return cleanKey(afterPrefix)
            }
        }
        // Handle rare case where user pasted `Bearer` directly followed by key without space
        if result.lowercased().hasPrefix("bearersk-") {
            result = String(result.dropFirst(6))
        }
        return result
    }

    public static func maskKey(_ raw: String) -> String {
        let clean = cleanKey(raw)
        guard !clean.isEmpty else { return "未设置" }
        if clean.count <= 8 { return "••••" }
        return "\(clean.prefix(4))••••\(clean.suffix(4))"
    }
}

public enum AppLogFormatter {
    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    public static func formatExportText(
        entries: [AppLogEntry],
        appVersion: String,
        systemInfo: String,
        activeModelInfo: String
    ) -> String {
        var lines: [String] = [
            "==========================================",
            "Scrita 诊断日志",
            "导出时间: \(isoFormatter.string(from: Date()))",
            "应用版本: \(appVersion)",
            "系统环境: \(systemInfo)",
            "当前模型: \(activeModelInfo)",
            "日志条数: \(entries.count)",
            "==========================================",
            ""
        ]
        for entry in entries {
            let ts = isoFormatter.string(from: entry.timestamp)
            lines.append("[\(ts)] [\(entry.category.label)] [\(entry.level.label)] \(entry.title)")
            if let detail = entry.detail, !detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                for detailLine in detail.split(separator: "\n", omittingEmptySubsequences: false) {
                    lines.append("  \(detailLine)")
                }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
