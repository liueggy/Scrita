import SwiftUI
import UIKit
import ScritaCore

/// Attach the hold to the actual text view, so the toolbar, transcript scroll,
/// and other windows never see or intercept dictation gestures.
struct VoicePromptField: UIViewRepresentable {
    @Binding var text: String
    let focus: FocusState<Bool>.Binding
    let prompt: String
    let enabled: Bool
    let onHold: () -> Void
    let onMove: (Double) -> Void
    let onLift: (Double) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.backgroundColor = .clear
        view.delegate = context.coordinator
        view.textContainerInset = UIEdgeInsets(top: 11, left: 6, bottom: 11, right: 6)
        view.textContainer.lineFragmentPadding = 0
        view.font = .preferredFont(forTextStyle: .subheadline)
        view.adjustsFontForContentSizeCategory = true
        view.accessibilityIdentifier = "assistant.composer"
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.addGestureRecognizer(context.coordinator.hold)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        if coordinator.hold.isEnabled != enabled { coordinator.hold.isEnabled = enabled }
        view.accessibilityLabel = prompt
        view.accessibilityHint = enabled ? "长按说话，松手填入文字，上滑取消。双击编辑。" : "双击编辑"
        if view.text != text, view.markedTextRange == nil {
            view.text = text
            view.selectedRange = NSRange(location: (text as NSString).length, length: 0)
            if view.isFirstResponder { view.scrollRangeToVisible(view.selectedRange) }
        }
        if focus.wrappedValue != view.isFirstResponder {
            DispatchQueue.main.async { [weak view, weak coordinator] in
                guard let view, let coordinator, view.window != nil else { return }
                if coordinator.parent.focus.wrappedValue { view.becomeFirstResponder() }
                else { view.resignFirstResponder() }
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let desired = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let line = uiView.font?.lineHeight ?? 18
        return CGSize(width: width, height: max(44, min(ceil(5 * line) + 22, desired)))
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: VoicePromptField
        private var origin: CGFloat = 0
        private var tracking = false

        init(_ parent: VoicePromptField) { self.parent = parent }

        lazy var hold: UILongPressGestureRecognizer = {
            let gesture = UILongPressGestureRecognizer(target: self, action: #selector(handle(_:)))
            gesture.minimumPressDuration = VoiceDraft.holdSeconds
            gesture.allowableMovement = 14
            gesture.delegate = self
            return gesture
        }()

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard parent.enabled, let view = gestureRecognizer.view as? UITextView,
                  view.markedTextRange == nil,
                  !view.isFirstResponder || view.selectedRange.length == 0 else { return false }
            origin = touch.location(in: nil).y
            return true
        }

        @objc private func handle(_ gesture: UILongPressGestureRecognizer) {
            // Window coordinates remain stable even if the keyboard or banner moves the field.
            let offset = Double(gesture.location(in: nil).y - origin)
            switch gesture.state {
            case .began:
                tracking = true
                parent.onHold()
            case .changed:
                if tracking { parent.onMove(offset) }
            case .ended:
                if tracking { parent.onLift(offset) }
                tracking = false
            case .cancelled, .failed:
                if tracking { parent.onCancel() }
                tracking = false
            default: break
            }
        }

        func textViewDidChange(_ textView: UITextView) { parent.text = textView.text }
        func textViewDidBeginEditing(_ textView: UITextView) { parent.focus.wrappedValue = true }
        func textViewDidEndEditing(_ textView: UITextView) { parent.focus.wrappedValue = false }
    }
}
