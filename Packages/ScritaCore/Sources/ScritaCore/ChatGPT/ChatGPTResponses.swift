import Foundation

/// Deltas are for presentation. Only a completed, well-formed Responses event
/// is eligible to change the script or dispatch a local function.
struct ChatGPTStream: Sendable {
    private(set) var completed = false
    private var text = ""
    private var summary = ""
    private var usage: AIChatUsage?
    private var calls: [AssistantFunctionCall] = []
    private var receivedBytes = 0
    private(set) var output: Data?
    private var lastUpdate = Date.distantPast

    mutating func push(_ line: String, update: (AIChatStreamSnapshot) -> Void) throws {
        guard !completed, line.hasPrefix("data:") else { return }
        receivedBytes += line.utf8.count
        guard receivedBytes <= 12 * 1024 * 1024 else { throw ChatGPTError.interrupted }
        let value = line.dropFirst(5).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let event = try? JSONSerialization.jsonObject(with: Data(value.utf8)) as? [String: Any],
              let type = event["type"] as? String else { throw ChatGPTError.interrupted }
        switch type {
        case "response.output_text.delta":
            text += event["delta"] as? String ?? ""
        case "response.reasoning_summary_text.delta":
            summary += event["delta"] as? String ?? ""
        case "response.failed", "response.incomplete", "error":
            let response = event["response"] as? [String: Any]
            let details = (response?["error"] ?? event["error"]) as? [String: Any]
            let code = (details?["code"] ?? event["code"]) as? String ?? ""
            if code.contains("limit") || code.contains("quota") { throw ChatGPTError.rateLimit }
            throw ChatGPTError.interrupted
        case "response.completed":
            guard let response = event["response"] as? [String: Any],
                  response["status"] as? String == "completed",
                  let items = response["output"] as? [[String: Any]] else { throw ChatGPTError.interrupted }
            var finalText = ""
            for item in items {
                if item["status"] as? String == "incomplete" { throw ChatGPTError.interrupted }
                switch item["type"] as? String {
                case "message":
                    for part in item["content"] as? [[String: Any]] ?? [] {
                        if part["type"] as? String == "output_text" { finalText += part["text"] as? String ?? "" }
                        if part["type"] as? String == "refusal" { finalText += part["refusal"] as? String ?? "" }
                    }
                case "function_call":
                    guard calls.count < 4, let id = item["call_id"] as? String,
                          let name = item["name"] as? String, let arguments = item["arguments"] as? String,
                          item["namespace"] == nil || item["namespace"] as? String == "scrita" else {
                        throw ChatGPTError.interrupted
                    }
                    calls.append(AssistantFunctionCall(id: id, name: name, arguments: arguments))
                case "reasoning": break
                default: throw ChatGPTError.interrupted
                }
            }
            text = finalText
            if !calls.isEmpty { output = try JSONSerialization.data(withJSONObject: items) }
            if let raw = response["usage"] as? [String: Any], let input = raw["input_tokens"] as? Int,
               let out = raw["output_tokens"] as? Int, (0...1_000_000_000).contains(input),
               (0...1_000_000_000).contains(out) {
                usage = AIChatUsage(promptTokens: input, completionTokens: out)
            }
            completed = true
        default: return
        }
        guard text.utf8.count + summary.utf8.count <= 2_097_152 else { throw ChatGPTError.interrupted }
        if completed || Date().timeIntervalSince(lastUpdate) > 0.04 {
            lastUpdate = Date()
            update(AIChatStreamSnapshot(reasoningText: summary, contentText: text, reasoningSeconds: 0))
        }
    }

    func result() throws -> AIChatResult {
        guard completed else { throw ChatGPTError.interrupted }
        return try OpenAICompatibleClient.validatedReply(content: text, reasoning: summary, seconds: nil,
                                                          usage: usage, calls: calls, finishReason: nil, completed: true)
    }
}

extension ChatGPTClient {
    static func payload(model: String, instructions: String, messages: [ChatMessage],
                        effort: ReasoningEffort, toolbox: AssistantToolbox?,
                        output: Data? = nil, exchange: AssistantToolExchange? = nil) throws -> Data {
        var input: [[String: Any]] = messages.map { message in
            if let image = message.imageDataBase64, message.role == .user {
                return ["role": "user", "content": [
                    ["type": "input_text", "text": message.text],
                    ["type": "input_image", "image_url": "data:image/jpeg;base64," + image]
                ]]
            }
            return ["role": message.role.rawValue, "content": message.text]
        }
        if let exchange {
            guard let output, let previous = try JSONSerialization.jsonObject(with: output) as? [[String: Any]] else {
                throw ChatGPTError.interrupted
            }
            input.append(contentsOf: previous)
            input += exchange.responses.map {
                ["type": "function_call_output", "call_id": $0.call.id, "output": $0.content]
            }
        }
        var payload: [String: Any] = [
            "model": model, "instructions": instructions, "input": input,
            "store": false, "stream": true
        ]
        if effort != .auto {
            payload["reasoning"] = ["effort": effort == .max ? "xhigh" : effort.rawValue]
        }
        if let toolbox, exchange == nil {
            let functions = toolbox.definitions.compactMap { definition -> [String: Any]? in
                guard var tool = definition["function"] as? [String: Any] else { return nil }
                tool["type"] = "function"
                tool["strict"] = false
                return tool
            }
            let namespace: [String: Any] = [
                "type": "namespace", "name": "scrita",
                "description": "Read-only local documentation and user-controlled preview choices.",
                "tools": functions
            ]
            payload["tools"] = [namespace]
            payload["include"] = ["reasoning.encrypted_content"]
        }
        return try JSONSerialization.data(withJSONObject: payload)
    }

    public func send(session: ChatGPTSession, model: String, instructions: String,
                     messages: [ChatMessage], effort: ReasoningEffort, toolbox: AssistantToolbox?,
                     onStream: @escaping @Sendable (AIChatStreamSnapshot) -> Void) async throws -> AIChatResult {
        let data = try Self.payload(model: model, instructions: instructions, messages: messages,
                                    effort: effort, toolbox: toolbox)
        let first: ChatGPTStream
        do {
            first = try await stream(data, session: session, update: onStream)
        } catch ChatGPTError.request(let status) where [400, 422].contains(status) && (toolbox != nil || effort != .auto) {
            // A model can lack custom tools or a particular effort level. Only
            // retry rejected requests. Never replay a partially generated reply.
            let plain = try Self.payload(model: model, instructions: instructions, messages: messages,
                                         effort: .auto, toolbox: nil)
            let reply = try await stream(plain, session: session, update: onStream).result()
            guard reply.calls.isEmpty else { throw ChatGPTError.interrupted }
            return reply
        }
        return try await OpenAICompatibleClient.resolveCalls(first.result(), toolbox: toolbox, onLog: nil,
                                                             onStream: onStream) { exchange in
            try Task.checkCancellation()
            let data = try Self.payload(model: model, instructions: instructions, messages: messages,
                                        effort: effort, toolbox: nil, output: first.output, exchange: exchange)
            return try await self.stream(data, session: session, update: onStream).result()
        }
    }
}
