import Foundation

public struct AIModelItem: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var label: String
    public var supportsVision: Bool
    public var isVisible: Bool

    public init(
        id: String,
        label: String? = nil,
        supportsVision: Bool? = nil,
        isVisible: Bool = true
    ) {
        self.id = id
        self.label = label ?? Self.formatDisplayName(for: id)
        self.supportsVision = supportsVision ?? Self.inferVisionSupport(for: id)
        self.isVisible = isVisible
    }

    public static func inferVisionSupport(for modelId: String) -> Bool {
        let lower = modelId.lowercased()
        let hints = ["gpt-4o", "gpt-4.1", "gpt-5", "claude-3", "claude-4", "claude-sonnet", "claude-opus", "claude-haiku", "gemini", "vision", "-vl", "vl-", "pixtral", "llava"]
        return hints.contains { lower.contains($0) }
    }

    public static func formatDisplayName(for modelId: String) -> String {
        let tail = modelId.split(separator: "/").last.map(String.init) ?? modelId
        return tail
    }
}

public struct AIProvider: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var baseURL: String
    public var models: [AIModelItem]
    public var lastLatencyMs: Int?

    public var visibleModels: [AIModelItem] {
        models.filter(\.isVisible)
    }

    public var hostLabel: String {
        let stripped = baseURL
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
        return stripped.split(separator: "/").first.map(String.init) ?? stripped
    }

    public init(
        id: UUID = UUID(),
        name: String,
        baseURL: String,
        models: [AIModelItem] = [],
        lastLatencyMs: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.models = models
        self.lastLatencyMs = lastLatencyMs
    }

    public static let legacyPlaceholderModelSets: [Set<String>] = [
        ["openai/gpt-5", "anthropic/claude-sonnet-4.5", "google/gemini-2.5-pro", "openai/gpt-4.1-mini"],
        ["gpt-4.1", "gpt-4o-mini"],
        ["deepseek-chat", "deepseek-reasoner"],
        ["gpt-4.1-mini"]
    ]

    public var hasOnlyLegacyPlaceholders: Bool {
        guard !models.isEmpty else { return false }
        let ids = Set(models.map(\.id))
        return Self.legacyPlaceholderModelSets.contains(ids)
    }

    public static var defaults: [AIProvider] {
        [
            AIProvider(
                name: "DeepSeek",
                baseURL: "https://api.deepseek.com/v1",
                models: []
            ),
            AIProvider(
                name: "OpenRouter",
                baseURL: "https://openrouter.ai/api/v1",
                models: []
            ),
            AIProvider(
                name: "OpenAI",
                baseURL: "https://api.openai.com/v1",
                models: []
            )
        ]
    }
}

public struct AIModelSelection: Codable, Equatable, Sendable {
    public var providerId: UUID
    public var modelId: String

    public init(providerId: UUID, modelId: String) {
        self.providerId = providerId
        self.modelId = modelId
    }
}

public struct AIProviderPreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let baseURL: String
    public let regionTag: String

    public init(id: String, name: String, baseURL: String, regionTag: String) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.regionTag = regionTag
    }

    public static let catalog: [AIProviderPreset] = [
        AIProviderPreset(id: "deepseek", name: "DeepSeek", baseURL: "https://api.deepseek.com/v1", regionTag: "官方"),
        AIProviderPreset(id: "openrouter", name: "OpenRouter", baseURL: "https://openrouter.ai/api/v1", regionTag: "聚合"),
        AIProviderPreset(id: "siliconflow", name: "硅基流动", baseURL: "https://api.siliconflow.cn/v1", regionTag: "国内"),
        AIProviderPreset(id: "bailian", name: "阿里云百炼", baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1", regionTag: "国内"),
        AIProviderPreset(id: "ark", name: "火山方舟", baseURL: "https://ark.cn-beijing.volces.com/api/v3", regionTag: "国内"),
        AIProviderPreset(id: "openai", name: "OpenAI", baseURL: "https://api.openai.com/v1", regionTag: "官方"),
        AIProviderPreset(id: "gemini", name: "Gemini", baseURL: "https://generativelanguage.googleapis.com/v1beta/openai", regionTag: "兼容"),
        AIProviderPreset(id: "moonshot", name: "Moonshot Kimi", baseURL: "https://api.moonshot.cn/v1", regionTag: "国内"),
        AIProviderPreset(id: "zhipu", name: "智谱 GLM", baseURL: "https://open.bigmodel.cn/api/paas/v4", regionTag: "国内"),
        AIProviderPreset(id: "groq", name: "Groq", baseURL: "https://api.groq.com/openai/v1", regionTag: "高速")
    ]
}
