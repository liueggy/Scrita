import Foundation

/// A retry belongs to the previous message. A repair belongs to the script.
/// Neither should consume a draft or pick up an unsent reference image.
public enum StudioPrompt: Sendable {
    case draft(text: String, editing: UUID?, reference: Data?)
    case retry(ChatMessage)
    case repair(instruction: String, label: String)

    public var text: String {
        switch self {
        case .draft(let text, _, _): return text
        case .retry(let previous): return previous.text
        case .repair(let instruction, _): return instruction
        }
    }

    public var displayText: String {
        if case .repair(_, let label) = self { return label }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var editID: UUID? {
        switch self {
        case .draft(_, let editing, _): return editing
        case .retry(let previous): return previous.id
        case .repair: return nil
        }
    }

    public var imageBase64: String? {
        switch self {
        case .draft(_, _, let reference): return reference?.base64EncodedString()
        case .retry(let previous): return previous.imageDataBase64
        case .repair: return nil
        }
    }

    public var isRepair: Bool {
        if case .repair = self { return true }
        return false
    }
}
