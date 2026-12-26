import Foundation

public struct SSEEvent: Equatable, Sendable {
    public let deltaContent: String?
    public let isDone: Bool

    public init(deltaContent: String? = nil, isDone: Bool = false) {
        self.deltaContent = deltaContent
        self.isDone = isDone
    }
}

/// Relaxed incremental parser for OpenAI-compatible Server-Sent Events streams.
public enum SSEParser {
    public static func parseLine(_ rawLine: String) -> SSEEvent? {
        let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard line.hasPrefix("data:") else { return nil }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" {
            return SSEEvent(deltaContent: nil, isDone: true)
        }
        guard let data = payload.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let choices = json["choices"] as? [[String: Any]], let first = choices.first {
            if let delta = first["delta"] as? [String: Any] {
                if let content = delta["content"] as? String {
                    return SSEEvent(deltaContent: content, isDone: false)
                }
            }
            if let message = first["message"] as? [String: Any], let content = message["content"] as? String {
                return SSEEvent(deltaContent: content, isDone: false)
            }
        }
        return nil
    }
}
