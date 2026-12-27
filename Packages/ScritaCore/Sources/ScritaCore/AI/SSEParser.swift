import Foundation

public struct SSEEvent: Equatable, Sendable {
    public let deltaContent: String?
    public let reasoningDelta: String?
    public let errorMessage: String?
    public let isDone: Bool

    public init(
        deltaContent: String? = nil,
        reasoningDelta: String? = nil,
        errorMessage: String? = nil,
        isDone: Bool = false
    ) {
        self.deltaContent = deltaContent
        self.reasoningDelta = reasoningDelta
        self.errorMessage = errorMessage
        self.isDone = isDone
    }
}

/// Relaxed incremental parser for OpenAI-compatible Server-Sent Events streams.
/// Supports DeepSeek `reasoning_content` deltas and inline SSE error payloads.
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

        if let choices = json["choices"] as? [[String: Any]], let first = choices.first {
            if let delta = first["delta"] as? [String: Any] {
                let rawContent = delta["content"] as? String
                let rawReasoning = (delta["reasoning_content"] as? String) ?? (delta["reasoning"] as? String)
                let content = (rawContent?.isEmpty == false) ? rawContent : nil
                let reasoning = (rawReasoning?.isEmpty == false) ? rawReasoning : nil
                if content != nil || reasoning != nil {
                    return SSEEvent(deltaContent: content, reasoningDelta: reasoning, isDone: false)
                }
            }
            if let message = first["message"] as? [String: Any],
               let content = message["content"] as? String,
               !content.isEmpty {
                return SSEEvent(deltaContent: content, isDone: false)
            }
        }
        return nil
    }
}
