import Foundation

/// The only read surface available to a provider. It owns immutable built-in API
/// snippets and, if explicitly shared, a projection of the last preview. It has
/// no access to URLSession, WebKit, the JS engine, files or Keychain.
public struct AssistantToolbox: Sendable {
    static let readName = "scrita_read"
    static let presentName = "scrita_present"
    static let reportID = "preview-report"

    private let report: String?

    public init() { report = nil }

    public init(family: WidgetFamily, diagnostics: [ScriptableDiagnostic], result: RuntimeExecutionResult?,
                statuses: [Int], network: Bool, dialogs: Bool, interactions: Bool) {
        report = AssistantTools.summary(family: family, diagnostics: diagnostics, result: result, statuses: statuses,
                                        network: network, dialogs: dialogs, interactions: interactions)
    }

    private var resources: [String] {
        (report == nil ? [] : [Self.reportID]) + ScriptableAPIDocItem.all.map(\.id)
    }

    var definitions: [[String: Any]] {
        let read: [String: Any] = [
            "name": Self.readName,
            "description": "Read a local Scrita API example or, if available, the current preview report. Request up to four resources in one round. Cannot access the network or secrets.",
            "parameters": [
                "type": "object",
                "properties": ["resource": ["type": "string", "enum": resources] as [String: Any]],
                "required": ["resource"], "additionalProperties": false
            ] as [String: Any]
        ]
        let present: [String: Any] = [
            "name": Self.presentName,
            "description": "Present one question, options and/or local action buttons. Use this alone when waiting for a decision. Does not run any actions.",
            "parameters": [
                "type": "object",
                "properties": [
                    "title": ["type": "string", "maxLength": 80] as [String: Any],
                    "choices": ["type": "array", "items": ["type": "string", "maxLength": 64] as [String: Any], "minItems": 2, "maxItems": 5] as [String: Any],
                    "multiple": ["type": "boolean"],
                    "actions": ["type": "array", "items": ["type": "string", "enum": StudioAction.allCases.map(\.id)] as [String: Any], "maxItems": 4] as [String: Any],
                    "reference": ["type": "string", "enum": ScriptableAPIDocItem.all.map(\.id)] as [String: Any]
                ] as [String: Any],
                "required": ["title"], "additionalProperties": false
            ] as [String: Any]
        ]
        return [read, present].map { ["type": "function", "function": $0] }
    }

    public var estimatedDefinitionTokens: Int {
        guard let bytes = try? JSONSerialization.data(withJSONObject: definitions) else { return 0 }
        return TokenEstimator.estimateTokens(String(decoding: bytes, as: UTF8.self))
    }

    enum Resolution {
        case present(AssistantCard)
        case read(AssistantToolExchange)
    }

    func resolve(_ reply: AIChatResult) throws -> Resolution {
        let calls = reply.calls
        guard (1...4).contains(calls.count), Set(calls.map(\.id)).count == calls.count,
              calls.allSatisfy({ !$0.id.isEmpty && $0.id.utf8.count <= 256 && $0.arguments.utf8.count <= 8192 }) else {
            throw OpenAIClientError.decodingError("工具调用不完整或超过单轮上限。")
        }
        if calls.count == 1, let call = calls.first, call.name == Self.presentName {
            guard let card = try? JSONDecoder().decode(AssistantCard.self, from: Data(call.arguments.utf8)) else {
                throw OpenAIClientError.decodingError("模型返回了无效选项，原代码未改动。")
            }
            return .present(card)
        }
        let responses = try calls.map { call -> AssistantToolExchange.Response in
            guard call.name == Self.readName,
                  let args = try? JSONSerialization.jsonObject(with: Data(call.arguments.utf8)) as? [String: String],
                  args.count == 1, let id = args["resource"] else {
                throw OpenAIClientError.decodingError("模型请求了不支持的工具。")
            }
            if id == Self.reportID, let report {
                return .init(call: call, label: "预览摘要", content: report)
            }
            guard let doc = ScriptableAPIDocItem.all.first(where: { $0.id == id }) else {
                throw OpenAIClientError.decodingError("无法读取未授权的资源。")
            }
            return .init(call: call, label: doc.name, content: "\(doc.signature)\n\(doc.summary)\n\(doc.example)")
        }
        return .read(.init(content: reply.content, reasoning: reply.reasoningText, responses: responses))
    }
}

/// Concatenates function arguments split across SSE frames. Bounds are applied
/// while collecting, before JSON is decoded or any follow-up request is made.
struct AssistantFunctionCall: Sendable, Equatable {
    var id = ""
    var name = ""
    var arguments = ""

    struct Fragment: Sendable, Equatable {
        let index: Int
        let id: String?
        let name: String?
        let arguments: String?

        static func decode(_ value: Any?) -> [Self] {
            guard let values = value as? [[String: Any]] else { return [] }
            return values.prefix(5).enumerated().map { offset, raw in
                let function = raw["function"] as? [String: Any]
                let valid = raw["type"] == nil || raw["type"] as? String == "function"
                return Self(index: valid ? (raw["index"] as? Int ?? offset) : -1,
                            id: raw["id"] as? String, name: function?["name"] as? String,
                            arguments: function?["arguments"] as? String)
            }
        }
    }

    struct Collector {
        private var pending: [Int: AssistantFunctionCall] = [:]
        var calls: [AssistantFunctionCall] { pending.keys.sorted().compactMap { pending[$0] } }

        mutating func append(_ fragments: [Fragment]) throws {
            for part in fragments {
                guard (0..<4).contains(part.index) else { throw OpenAIClientError.decodingError("工具数量超过限制。") }
                var call = pending[part.index] ?? AssistantFunctionCall()
                if let id = part.id, !id.isEmpty {
                    guard call.id.isEmpty || call.id == id else { throw OpenAIClientError.decodingError("工具编号冲突。") }
                    call.id = id
                }
                call.name += part.name ?? ""
                call.arguments += part.arguments ?? ""
                guard call.id.utf8.count <= 256, call.name.utf8.count <= 64, call.arguments.utf8.count <= 8192 else {
                    throw OpenAIClientError.decodingError("工具参数超过限制。")
                }
                pending[part.index] = call
            }
        }
    }
}

struct AssistantToolExchange: Sendable {
    struct Response: Sendable {
        let call: AssistantFunctionCall
        let label: String
        let content: String
    }

    let content: String
    let reasoning: String?
    let responses: [Response]

    var messages: [[String: Any]] {
        let calls = responses.map { response -> [String: Any] in
            let call = response.call
            return ["type": "function", "id": call.id, "function": ["name": call.name, "arguments": call.arguments]]
        }
        var assistant: [String: Any] = ["role": "assistant", "content": content, "tool_calls": calls]
        if let reasoning, !reasoning.isEmpty { assistant["reasoning_content"] = reasoning }
        return [assistant] + responses.map { ["role": "tool", "tool_call_id": $0.call.id, "content": $0.content] }
    }
}

enum AssistantToolRound: Sendable {
    case disabled
    case offer(AssistantToolbox)
    case finish(AssistantToolExchange)

    var offersTools: Bool {
        if case .offer = self { return true }
        return false
    }

    func prepare(_ data: Data) throws -> Data {
        if case .disabled = self { return data }
        guard var body = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              var messages = body["messages"] as? [[String: Any]] else { throw OpenAIClientError.emptyResponse }
        switch self {
        case .offer(let toolbox):
            body["tools"] = toolbox.definitions
        case .finish(let exchange):
            // No tools in this request. There can never be a recursive call loop.
            messages.append(contentsOf: exchange.messages)
            body["messages"] = messages
        case .disabled: break
        }
        return try JSONSerialization.data(withJSONObject: body)
    }
}
