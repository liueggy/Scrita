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
        view.addGestureRecognizer(context.coordinator.touch.gesture)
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
    final class Coordinator: NSObject, UITextViewDelegate {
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

        func textViewDidChange(_ textView: UITextView) { parent.text = textView.text }
        func textViewDidBeginEditing(_ textView: UITextView) { parent.focus.wrappedValue = true }
        func textViewDidEndEditing(_ textView: UITextView) { parent.focus.wrappedValue = false }
    }
}
