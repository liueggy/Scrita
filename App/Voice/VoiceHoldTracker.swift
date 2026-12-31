import UIKit
import ScritaCore

/// Use the same recognition threshold and coordinate space for the composer
/// and for practice in Settings. No model or microphone is needed here.
@MainActor
final class VoiceHoldTracker: NSObject, UIGestureRecognizerDelegate {
    enum Event { case hold, move(Double), lift(Double), cancel }
    var send: (Event) -> Void
    private var origin: CGFloat = 0
    private(set) var tracking = false
    weak var editor: UITextView?

    init(send: @escaping (Event) -> Void) { self.send = send }

    lazy var gesture: UILongPressGestureRecognizer = {
        let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(receive(_:)))
        recognizer.minimumPressDuration = VoiceDraft.holdSeconds
        recognizer.allowableMovement = 14
        recognizer.delegate = self
        return recognizer
    }()

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if let field = editor {
            guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isSwitchControlRunning,
                  field.markedTextRange == nil,
                  !field.isFirstResponder || field.selectedRange.length == 0 else { return false }
        }
        guard !tracking else { return false }
        origin = touch.location(in: nil).y
        return true
    }

    // A focused text view has its own long press for the caret and edit menu.
    // Let dictation win that competition only. Taps, double-taps, scrolling,
    // marked text, and dragging a selection still belong to the editor.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool {
        guard gestureRecognizer === gesture, let editor,
              other is UILongPressGestureRecognizer, let host = other.view else { return false }
        return host === editor || host.isDescendant(of: editor)
    }

    @objc private func receive(_ recognizer: UILongPressGestureRecognizer) {
        // Moving the keyboard or the banner must not change the cancel distance.
        let offset = Double(recognizer.location(in: nil).y - origin)
        switch recognizer.state {
        case .began:
            tracking = true
            send(.hold)
        case .changed:
            if tracking { send(.move(offset)) }
        case .ended:
            if tracking { send(.lift(offset)) }
            tracking = false
        case .cancelled, .failed:
            if tracking { send(.cancel) }
            tracking = false
        default: break
        }
    }
}
