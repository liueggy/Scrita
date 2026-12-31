import SwiftUI
import UIKit
import ScritaCore

/// While idle, the editor displays the draft but does not receive the finger's
/// initial touch. A short release explicitly focuses it. A hold belongs to this
/// host until the finger lifts, even if a keyboard or an edit menu disappears.
@MainActor
final class VoicePromptHost: UIView {
    let editor = UITextView()
    var holdEnabled = false

    var routesTouch: Bool {
        holdEnabled && !editor.isFirstResponder && !UIAccessibility.isVoiceOverRunning
            && !UIAccessibility.isSwitchControlRunning
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        editor.frame = bounds
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let target = super.hitTest(point, with: event) else { return nil }
        return routesTouch ? self : target
    }
}

struct VoicePromptField: UIViewRepresentable {
    @Binding var text: String
    let focus: Binding<Bool>
    let prompt: String
    let enabled: Bool
    let holdPad: Bool
    let onHold: () -> Void
    let onMove: (Double) -> Void
    let onLift: (Double) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> VoicePromptHost {
        let host = VoicePromptHost()
        let view = host.editor
        host.addSubview(view)
        view.backgroundColor = .clear
        view.delegate = context.coordinator
        view.textContainerInset = UIEdgeInsets(top: 12, left: 6, bottom: 12, right: 6)
        view.textContainer.lineFragmentPadding = 0
        view.font = .preferredFont(forTextStyle: .subheadline)
        view.adjustsFontForContentSizeCategory = true
        view.accessibilityIdentifier = "assistant.composer"
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let coordinator = context.coordinator
        coordinator.touch.editor = view
        let hold = coordinator.touch.gesture
        host.addGestureRecognizer(hold)
        host.addGestureRecognizer(coordinator.tap)
        coordinator.tap.require(toFail: hold)
        host.addGestureRecognizer(coordinator.pan)
        coordinator.pan.require(toFail: hold)
        return host
    }

    func updateUIView(_ host: VoicePromptHost, context: Context) {
        let view = host.editor
        let coordinator = context.coordinator
        coordinator.parent = self
        host.holdEnabled = enabled
        if coordinator.touch.gesture.isEnabled != enabled { coordinator.touch.gesture.isEnabled = enabled }
        view.accessibilityLabel = prompt
        if holdPad {
            view.accessibilityHint = "长按说话，上滑取消。使用键盘按钮返回编辑。"
        } else {
            view.accessibilityHint = enabled ? "双击编辑，也可用语音输入操作开始听写。" : "双击编辑"
        }
        if view.text != text, view.markedTextRange == nil {
            view.text = text
            view.selectedRange = NSRange(location: text.utf16.count, length: 0)
            view.scrollRangeToVisible(view.selectedRange)
        }
        coordinator.applyFocusRequest(to: view)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: VoicePromptHost, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let line = uiView.editor.font?.lineHeight ?? 18
        if holdPad { return CGSize(width: width, height: max(46, ceil(line) + 24)) }
        let desired = uiView.editor.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: width, height: max(46, min(ceil(5 * line) + 24, desired)))
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: VoicePromptField
        init(_ parent: VoicePromptField) { self.parent = parent }

        lazy var touch = VoiceHoldTracker { [weak self] event in
            guard let self else { return }
            switch event {
            case .hold:
                // The recognizer is on the persistent host, not on UIKit's
                // editing interaction, so ending editing cannot steal a lift.
                parent.focus.wrappedValue = false
                parent.onHold()
            case .move(let offset): parent.onMove(offset)
            case .lift(let offset): parent.onLift(offset)
            case .cancel: parent.onCancel()
            }
        }

        lazy var tap: UITapGestureRecognizer = {
            let gesture = UITapGestureRecognizer(target: self, action: #selector(edit(_:)))
            gesture.delegate = self
            return gesture
        }()

        lazy var pan: UIPanGestureRecognizer = {
            let gesture = UIPanGestureRecognizer(target: self, action: #selector(scroll(_:)))
            gesture.maximumNumberOfTouches = 1
            gesture.delegate = self
            return gesture
        }()

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // A short press on the dedicated pad never switches to typing.
            guard !parent.holdPad, let host = gestureRecognizer.view as? VoicePromptHost, host.routesTouch else { return false }
            let view = host.editor
            return gestureRecognizer === tap || view.contentSize.height > view.bounds.height + 1
        }

        @objc private func scroll(_ recognizer: UIPanGestureRecognizer) {
            guard let host = recognizer.view as? VoicePromptHost, host.routesTouch else { return }
            let view = host.editor
            let delta = recognizer.translation(in: host).y
            recognizer.setTranslation(.zero, in: host)
            let maxY = max(0, view.contentSize.height - view.bounds.height)
            view.contentOffset.y = min(maxY, max(0, view.contentOffset.y - delta))
        }

        private var acceptingTap = false

        @objc private func edit(_ recognizer: UITapGestureRecognizer) {
            guard !parent.holdPad, recognizer.state == .ended, let host = recognizer.view as? VoicePromptHost,
                  host.routesTouch, !touch.tracking else { return }
            let field = host.editor
            // Resolve the cursor before the keyboard moves the composer.
            let point = recognizer.location(in: field)
            let end = field.endOfDocument
            let caret = field.caretRect(for: end)
            let rtl = field.baseWritingDirection(for: end, in: .backward) == .rightToLeft
            let trailing = rtl ? point.x < caret.minX : point.x > caret.maxX
            let after = point.y > caret.maxY || (point.y >= caret.minY && trailing)
            let position = after ? end : (field.closestPosition(to: point) ?? end)
            let index = field.offset(from: field.beginningOfDocument, to: position)
            acceptingTap = true
            defer { acceptingTap = false }
            guard field.becomeFirstResponder(), field.markedTextRange == nil else { return }
            field.selectedRange = NSRange(location: min(field.text.utf16.count, max(0, index)), length: 0)
            field.scrollRangeToVisible(field.selectedRange)
        }

        func textViewShouldBeginEditing(_ textView: UITextView) -> Bool {
            guard !touch.tracking else { return false }
            guard let host = textView.superview as? VoicePromptHost, host.routesTouch else { return true }
            // UIKit may request focus before a long press has had time to
            // recognize. Only a completed tap or an explicit edit can opt in.
            return acceptingTap || parent.focus.wrappedValue
        }

        // Reconcile only explicit external changes (e.g. editing an earlier
        // prompt). A re-render must not supersede a keyboard tap or a hold.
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
