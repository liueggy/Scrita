import SwiftUI
import UIKit
import ScritaCore

/// Attach the hold to the actual text view, so the toolbar, transcript scroll,
/// and other windows never see or intercept dictation gestures.
struct VoicePromptField: UIViewRepresentable {
    @Binding var text: String
    let focus: Binding<Bool>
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
        view.addGestureRecognizer(context.coordinator.touch.gesture)
        view.addGestureRecognizer(context.coordinator.resumeTyping)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        if coordinator.touch.gesture.isEnabled != enabled { coordinator.touch.gesture.isEnabled = enabled }
        view.accessibilityLabel = prompt
        view.accessibilityHint = enabled ? "长按说话，松手填入文字，上滑取消。双击编辑。" : "双击编辑"
        if view.text != text, view.markedTextRange == nil {
            view.text = text
            view.selectedRange = NSRange(location: (text as NSString).length, length: 0)
            if view.isFirstResponder { view.scrollRangeToVisible(view.selectedRange) }
        }
        coordinator.applyFocusRequest(to: view)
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
        init(_ parent: VoicePromptField) { self.parent = parent }

        lazy var touch = VoiceHoldTracker { [weak self] event in
            guard let self else { return }
            switch event {
            case .hold: parent.onHold()
            case .move(let offset): parent.onMove(offset)
            case .lift(let offset): parent.onLift(offset)
            case .cancel: parent.onCancel()
            }
        }

        // Resolve a tap in the trailing blank area *before* the keyboard and
        // collapsing preview move the editor. Leave taps on text to UIKit.
        lazy var resumeTyping: UITapGestureRecognizer = {
            let tap = UITapGestureRecognizer(target: self, action: #selector(tappedAfterText(_:)))
            tap.cancelsTouchesInView = false
            tap.delaysTouchesEnded = false
            tap.delegate = self
            return tap
        }()

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let field = gestureRecognizer.view as? UITextView, !field.isFirstResponder,
                  field.hasText, field.markedTextRange == nil, field.selectedRange.length == 0 else { return false }
            let end = field.endOfDocument
            let caret = field.caretRect(for: end)
            let point = touch.location(in: field)
            guard caret.height > 0, point.y >= caret.minY - 6 else { return false }
            if point.y > caret.maxY + 6 { return true }
            let rtl = field.baseWritingDirection(for: end, in: .backward) == .rightToLeft
            return rtl ? point.x < caret.minX - 6 : point.x > caret.maxX + 6
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool { gestureRecognizer === resumeTyping }

        @objc private func tappedAfterText(_ tap: UITapGestureRecognizer) {
            guard let field = tap.view as? UITextView else { return }
            let draft = field.text
            DispatchQueue.main.async { [weak field] in
                guard let field, field.isFirstResponder, field.text == draft,
                      field.markedTextRange == nil, field.selectedRange.length == 0 else { return }
                let end = field.endOfDocument
                field.selectedTextRange = field.textRange(from: end, to: end)
            }
        }

        // UIKit reports taps and interactive keyboard dismissal. Only issue
        // responder commands for a new request from the outer SwiftUI controls.
        // Rendering the first character must never trigger a stale resignation.
        private var focused = false

        func applyFocusRequest(to view: UITextView) {
            let requested = parent.focus.wrappedValue
            guard requested != focused else { return }
            focused = requested
            guard requested != view.isFirstResponder else { return }
            DispatchQueue.main.async { [weak self, weak view] in
                guard let self, let view, view.window != nil,
                      self.focused == requested, self.parent.focus.wrappedValue == requested,
                      view.isFirstResponder != requested else { return }
                if requested { view.becomeFirstResponder() }
                else { view.resignFirstResponder() }
            }
        }

        func textViewDidChange(_ textView: UITextView) { parent.text = textView.text }

        func textViewDidBeginEditing(_ textView: UITextView) {
            focused = true
            parent.focus.wrappedValue = true
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            focused = false
            parent.focus.wrappedValue = false
        }
    }
}
