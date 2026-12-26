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

    public static var defaults: [AIProvider] {
        [
            AIProvider(
                name: "OpenRouter",
                baseURL: "https://openrouter.ai/api/v1",
                models: [
                    AIModelItem(id: "openai/gpt-5", label: "GPT-5", supportsVision: true, isVisible: true),
                    AIModelItem(id: "anthropic/claude-sonnet-4.5", label: "Claude 4.5 Sonnet", supportsVision: true, isVisible: true),
                    AIModelItem(id: "google/gemini-2.5-pro", label: "Gemini 2.5 Pro", supportsVision: true, isVisible: true),
                    AIModelItem(id: "openai/gpt-4.1-mini", label: "GPT-4.1 Mini", supportsVision: true, isVisible: false)
                ]
            ),
            AIProvider(
                name: "OpenAI",
                baseURL: "https://api.openai.com/v1",
                models: [
                    AIModelItem(id: "gpt-4.1", label: "GPT-4.1", supportsVision: true, isVisible: true),
                    AIModelItem(id: "gpt-4o-mini", label: "GPT-4o Mini", supportsVision: true, isVisible: true)
                ]
            ),
            AIProvider(
                name: "DeepSeek",
                baseURL: "https://api.deepseek.com/v1",
                models: [
                    AIModelItem(id: "deepseek-chat", label: "DeepSeek V3", supportsVision: false, isVisible: true),
                    AIModelItem(id: "deepseek-reasoner", label: "DeepSeek R1", supportsVision: false, isVisible: true)
                ]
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
