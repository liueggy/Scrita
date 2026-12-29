import UIKit
import ScritaCore

/// Use the same recognition threshold and coordinate space for the composer
/// and for practice in Settings. No model or microphone is needed here.
@MainActor
final class VoiceHoldTracker: NSObject, UIGestureRecognizerDelegate {
    enum Event { case hold, move(Double), lift(Double), cancel }
    var send: (Event) -> Void
    private var origin: CGFloat = 0
    private var tracking = false

    init(send: @escaping (Event) -> Void) { self.send = send }

    lazy var gesture: UILongPressGestureRecognizer = {
        let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(receive(_:)))
        recognizer.minimumPressDuration = VoiceDraft.holdSeconds
        recognizer.allowableMovement = 14
        recognizer.delegate = self
        return recognizer
    }()

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if let field = gestureRecognizer.view as? UITextView,
           field.markedTextRange != nil || (field.isFirstResponder && field.selectedRange.length > 0) {
            return false
        }
        guard !tracking else { return false }
        origin = touch.location(in: nil).y
        return true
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
