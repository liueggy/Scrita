import Foundation

/// The recognizer keeps its own text until lift. Never commit a hypothesis to
/// the composer or publish the result of an interrupted or superseded gesture.
public struct VoiceDraft: Sendable {
    public enum Phase: Equatable, Sendable {
        case idle, listening, cancelOnLift, finishing
    }

    public static let holdSeconds: TimeInterval = 0.38
    public static let maximumSeconds = 60
    public private(set) var phase: Phase = .idle
    public private(set) var id: UUID?
    private var initialText = ""

    public init() {}

    public mutating func begin(text: String) -> UUID? {
        guard phase == .idle else { return nil }
        let token = UUID()
        id = token
        initialText = text
        phase = .listening
        return token
    }

    /// Hysteresis keeps the cancel state stable on small finger movements.
    public mutating func move(verticalOffset: Double) {
        if phase == .listening, verticalOffset <= -64 { phase = .cancelOnLift }
        else if phase == .cancelOnLift, verticalOffset >= -40 { phase = .listening }
    }

    /// Returns the only token allowed to deliver a final transcript.
    public mutating func lift(verticalOffset: Double) -> UUID? {
        move(verticalOffset: verticalOffset)
        if phase == .cancelOnLift { cancel() }
        guard phase == .listening else { return nil }
        phase = .finishing
        return id
    }

    public mutating func cancel() { self = VoiceDraft() }

    public mutating func commit(_ text: String, for token: UUID, currentText: String) -> String? {
        guard id == token, phase == .finishing else { return nil }
        defer { cancel() }
        let dictated = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard currentText == initialText, !dictated.isEmpty else { return nil }
        let separator = currentText.isEmpty || currentText.last?.isWhitespace == true ? "" : "\n"
        return currentText + separator + dictated
    }
}

/// TinyASR C API v10 returns a sequence of JSON events, not text deltas.
/// A partial replaces the preceding hypothesis, while commits append once.
public struct VoiceTranscript: Sendable {
    private struct Word: Decodable, Sendable {
        let text: String
        let join: Bool?
    }
    private struct Event: Decodable {
        let type: String
        let words: [Word]?
        let open: [Word]?
        let tail: [Word]?
    }

    public init() {}
    public private(set) var committed = ""
    public private(set) var preview = ""
    /// Keep the changing tail out of the UI. A short final utterance still
    /// appears in full as soon as the engine commits it.
    public private(set) var displayText = ""

    public mutating func consume(_ json: Data) throws {
        let events = try JSONDecoder().decode([Event].self, from: json)
        for event in events {
            switch event.type {
            case "commit", "replace":
                committed = Self.append(event.words ?? [], to: event.type == "replace" ? "" : committed)
                preview = committed
                displayText = committed
            case "partial":
                let next = Self.append((event.open ?? []) + (event.tail ?? []), to: committed)
                guard next != preview else { continue }
                let stable = next.commonPrefix(with: preview)
                displayText = stable.count >= 3 ? stable : committed
                preview = next
            default: break // End-of-utterance never means "send".
            }
        }
    }

    private static func append(_ words: [Word], to base: String) -> String {
        var result = base
        for word in words where !word.text.isEmpty {
            // New utterances omit "join" even after a Chinese sentence stop.
            if let last = result.last, word.join != true, !last.isWhitespace,
               !"。！？".contains(last) {
                result.append(" ")
            }
            result += word.text
        }
        return result
    }
}
