import Foundation

public struct AIChatUsage: Equatable, Sendable {
    public let promptTokens: Int
    public let completionTokens: Int
    public var totalTokens: Int { promptTokens + completionTokens }

    public init(promptTokens: Int, completionTokens: Int) {
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
    }
}

public struct SSEEvent: Equatable, Sendable {
    public let deltaContent: String?
    public let reasoningDelta: String?
    public let errorMessage: String?
    public let usage: AIChatUsage?
    public let isDone: Bool
    var toolFragments: [AssistantFunctionCall.Fragment] = []
    var finishReason: String?

    public init(
        deltaContent: String? = nil,
        reasoningDelta: String? = nil,
        errorMessage: String? = nil,
        usage: AIChatUsage? = nil,
        isDone: Bool = false
    ) {
        self.deltaContent = deltaContent
        self.reasoningDelta = reasoningDelta
        self.errorMessage = errorMessage
        self.usage = usage
        self.isDone = isDone
    }
}

/// Relaxed incremental parser for OpenAI-compatible Server-Sent Events streams.
/// Supports DeepSeek `reasoning_content` deltas, inline SSE error payloads, and optional `usage`.
public enum SSEParser {
    public static func parseLine(_ rawLine: String) -> SSEEvent? {
        let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard line.hasPrefix("data:") else { return nil }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" {
            return SSEEvent(isDone: true)
        }
        guard let data = payload.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        if let errObj = json["error"] {
            if let errDict = errObj as? [String: Any], let msg = errDict["message"] as? String {
                return SSEEvent(errorMessage: msg, isDone: true)
            }
            if let errStr = errObj as? String, !errStr.isEmpty {
                return SSEEvent(errorMessage: errStr, isDone: true)
            }
        }

        var parsedUsage: AIChatUsage?
        if let usageDict = json["usage"] as? [String: Any],
           let pt = usageDict["prompt_tokens"] as? Int,
           let ct = usageDict["completion_tokens"] as? Int {
            parsedUsage = AIChatUsage(promptTokens: pt, completionTokens: ct)
        }

        if let choices = json["choices"] as? [[String: Any]], let first = choices.first {
            let delta = (first["delta"] as? [String: Any]) ?? (first["message"] as? [String: Any])
            let rawContent = delta?["content"] as? String
            let rawReasoning = (delta?["reasoning_content"] as? String) ?? (delta?["reasoning"] as? String)
            var event = SSEEvent(
                deltaContent: rawContent?.isEmpty == false ? rawContent : nil,
                reasoningDelta: rawReasoning?.isEmpty == false ? rawReasoning : nil,
                usage: parsedUsage
            )
            event.toolFragments = AssistantFunctionCall.Fragment.decode(delta?["tool_calls"])
            event.finishReason = first["finish_reason"] as? String
            if event.deltaContent != nil || event.reasoningDelta != nil || parsedUsage != nil ||
                !event.toolFragments.isEmpty || event.finishReason != nil { return event }
        }
        if let parsedUsage {
            return SSEEvent(usage: parsedUsage, isDone: false)
        }
        return nil
    }
}

/// A single accumulator for URLSession.AsyncBytes on Apple platforms and buffered
/// SSE responses on platforms without that API. Keeps tool JSON out of prose.
struct ChatStreamAccumulator {
    private var tools = AssistantFunctionCall.Collector()
    private var content = ""
    private var reasoning = ""
    private var usage: AIChatUsage?
    private var reasoningStart: Date?
    private var reasoningEnd: Date?
    private var finishReason: String?
    private var lastEmit = Date.distantPast
    private(set) var sawDone = false

    var snapshot: AIChatStreamSnapshot {
        let interval = reasoningStart.map { (reasoningEnd ?? Date()).timeIntervalSince($0) }
        var snap = AIChatStreamSnapshot(reasoningText: reasoning, contentText: content,
                                        reasoningSeconds: interval.map { max(1, Int($0)) } ?? 0)
        if let first = tools.calls.first {
            snap.toolLabel = first.name == AssistantToolbox.presentName ? "整理选项" : "准备查阅资料"
        }
        return snap
    }

    mutating func push(_ line: String, onStream: (AIChatStreamSnapshot) -> Void) throws {
        guard !sawDone, let event = SSEParser.parseLine(line) else { return }
        if let message = event.errorMessage { throw OpenAIClientError.httpError(200, message) }
        if let value = event.usage { usage = value }
        if let reason = event.finishReason { finishReason = reason }
        let hasNewText = event.reasoningDelta != nil || event.deltaContent != nil
        let firstPiece = (reasoning.isEmpty && event.reasoningDelta != nil) ||
            (content.isEmpty && event.deltaContent != nil) || (tools.calls.isEmpty && !event.toolFragments.isEmpty)
        try tools.append(event.toolFragments)
        let now = Date()
        if let thought = event.reasoningDelta {
            if reasoningStart == nil { reasoningStart = now }
            reasoning += thought
        }
        if let delta = event.deltaContent {
            if reasoningStart != nil && reasoningEnd == nil { reasoningEnd = now }
            content += delta
        }
        if firstPiece || (hasNewText && now.timeIntervalSince(lastEmit) >= 0.07) {
            lastEmit = now
            onStream(snapshot)
        }
        sawDone = event.isDone
    }

    func finish(onStream: (AIChatStreamSnapshot) -> Void) throws -> AIChatResult {
        let snap = snapshot
        onStream(snap)
        if snap.contentText.isEmpty && snap.reasoningText.isEmpty && tools.calls.isEmpty && finishReason == nil {
            throw OpenAIClientError.emptyResponse
        }
        return try OpenAICompatibleClient.validatedReply(
            content: content, reasoning: reasoning, seconds: reasoning.isEmpty ? nil : snap.reasoningSeconds,
            usage: usage, calls: tools.calls, finishReason: finishReason, completed: sawDone || finishReason != nil
        )
    }
}
