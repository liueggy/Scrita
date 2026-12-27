import SwiftUI
import UIKit
import Runestone
import TreeSitterJavaScriptRunestone

private struct ScritaCharacterPair: CharacterPair {
    let leading: String
    let trailing: String
}

final class ScritaRunestoneTheme: Runestone.Theme {
    let font: UIFont
    let textColor: UIColor
    let gutterBackgroundColor: UIColor
    let gutterHairlineColor: UIColor
    let lineNumberColor: UIColor
    let lineNumberFont: UIFont
    let selectedLineBackgroundColor: UIColor
    let selectedLinesLineNumberColor: UIColor
    let selectedLinesGutterBackgroundColor: UIColor
    let invisibleCharactersColor: UIColor
    let pageGuideHairlineColor: UIColor
    let pageGuideBackgroundColor: UIColor
    let markedTextBackgroundColor: UIColor
    private let isDark: Bool
    private let highContrast: Bool

    init(fontSize: Int, isDark: Bool, highContrast: Bool) {
        self.isDark = isDark
        self.highContrast = highContrast
        let cgSize = CGFloat(max(11, min(20, fontSize)))
        self.font = .monospacedSystemFont(ofSize: cgSize, weight: .regular)
        self.lineNumberFont = .monospacedSystemFont(ofSize: max(10, cgSize - 1), weight: .regular)

        if isDark {
            self.textColor = highContrast ? .white : UIColor(hex: "#E5E7EB")
            let bg = highContrast ? UIColor.black : UIColor(hex: "#111216")
            self.gutterBackgroundColor = bg
            self.gutterHairlineColor = UIColor.white.withAlphaComponent(0.08)
            self.lineNumberColor = UIColor(hex: "#6E6E73")
            self.selectedLineBackgroundColor = UIColor.white.withAlphaComponent(0.06)
            self.selectedLinesLineNumberColor = UIColor(hex: "#E5E7EB")
            self.selectedLinesGutterBackgroundColor = bg
            self.invisibleCharactersColor = UIColor.white.withAlphaComponent(0.18)
            self.pageGuideHairlineColor = UIColor.white.withAlphaComponent(0.08)
            self.pageGuideBackgroundColor = bg
            self.markedTextBackgroundColor = UIColor.white.withAlphaComponent(0.16)
        } else {
            self.textColor = highContrast ? UIColor(hex: "#090D16") : UIColor(hex: "#0F172A")
            let bg = highContrast ? UIColor.white : UIColor(hex: "#F8FAFC")
            self.gutterBackgroundColor = bg
            self.gutterHairlineColor = UIColor.black.withAlphaComponent(0.08)
            self.lineNumberColor = UIColor(hex: "#94A3B8")
            self.selectedLineBackgroundColor = UIColor.black.withAlphaComponent(0.04)
            self.selectedLinesLineNumberColor = UIColor(hex: "#0F172A")
            self.selectedLinesGutterBackgroundColor = bg
            self.invisibleCharactersColor = UIColor.black.withAlphaComponent(0.18)
            self.pageGuideHairlineColor = UIColor.black.withAlphaComponent(0.08)
            self.pageGuideBackgroundColor = bg
            self.markedTextBackgroundColor = UIColor.black.withAlphaComponent(0.08)
        }
    }

    func textColor(for highlightName: String) -> UIColor? {
        let base = highlightName.split(separator: ".").first.map(String.init) ?? highlightName
        switch base {
        case "comment":
            return UIColor(hex: "#6B7280")
        case "keyword":
            return isDark ? UIColor(hex: "#C084FC") : UIColor(hex: "#7C3AED")
        case "string":
            return isDark ? UIColor(hex: "#6EE7B7") : UIColor(hex: "#059669")
        case "number":
            return isDark ? UIColor(hex: "#FCD34D") : UIColor(hex: "#D97706")
        case "function", "constructor":
            return isDark ? UIColor(hex: "#60A5FA") : UIColor(hex: "#2563EB")
        case "type":
            return isDark ? UIColor(hex: "#67E8F9") : UIColor(hex: "#0284C7")
        case "property":
            return isDark ? UIColor(hex: "#FDA4AF") : UIColor(hex: "#BE123C")
        case "constant":
            return isDark ? UIColor(hex: "#FBBF24") : UIColor(hex: "#B45309")
        case "operator":
            return isDark ? UIColor(hex: "#E5E7EB") : UIColor(hex: "#334155")
        default:
            return nil
        }
    }
}

struct ScritaCodeEditorView: UIViewRepresentable {
    @Binding var text: String
    var fontSize: Int
    var wordWrap: Bool
    var highContrast: Bool
    var isDark: Bool
    var pendingInsert: String?
    var undoTrigger: Int
    var redoTrigger: Int = 0
    var searchTargetRange: NSRange? = nil
    var onInsertHandled: () -> Void
    var onSearchRangeHandled: (() -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> TextView {
        let tv = TextView()
        tv.editorDelegate = context.coordinator
        tv.showLineNumbers = true
        tv.isLineWrappingEnabled = wordWrap
        tv.autocorrectionType = .no
        tv.autocapitalizationType = .none
        tv.smartQuotesType = .no
        tv.smartDashesType = .no
        tv.keyboardType = .asciiCapable
        tv.textContainerInset = UIEdgeInsets(top: 12, left: 6, bottom: 20, right: 12)
        tv.lineHeightMultiplier = 1.28
        tv.characterPairs = [
            ScritaCharacterPair(leading: "(", trailing: ")"),
            ScritaCharacterPair(leading: "{", trailing: "}"),
            ScritaCharacterPair(leading: "[", trailing: "]"),
            ScritaCharacterPair(leading: "\"", trailing: "\""),
            ScritaCharacterPair(leading: "'", trailing: "'"),
            ScritaCharacterPair(leading: "`", trailing: "`")
        ]

        let theme = ScritaRunestoneTheme(fontSize: fontSize, isDark: isDark, highContrast: highContrast)
        let state = TextViewState(text: text, theme: theme, language: .javaScript)
        tv.setState(state)
        tv.backgroundColor = theme.gutterBackgroundColor
        context.coordinator.lastUndoTrigger = undoTrigger
        context.coordinator.lastRedoTrigger = redoTrigger
        context.coordinator.lastThemeKey = "\(fontSize)-\(isDark)-\(highContrast)"
        return tv
    }

    func updateUIView(_ uiView: TextView, context: Context) {
        context.coordinator.parent = self
        uiView.isLineWrappingEnabled = wordWrap

        let themeKey = "\(fontSize)-\(isDark)-\(highContrast)"
        if context.coordinator.lastThemeKey != themeKey || (!context.coordinator.isUpdatingFromEditor && uiView.text != text) {
            let theme = ScritaRunestoneTheme(fontSize: fontSize, isDark: isDark, highContrast: highContrast)
            let state = TextViewState(text: text, theme: theme, language: .javaScript)
            uiView.setState(state)
            uiView.backgroundColor = theme.gutterBackgroundColor
            context.coordinator.lastThemeKey = themeKey
        }

        if let insert = pendingInsert {
            uiView.insertText(insert)
            DispatchQueue.main.async { onInsertHandled() }
        }

        if context.coordinator.lastUndoTrigger != undoTrigger {
            context.coordinator.lastUndoTrigger = undoTrigger
            uiView.undoManager?.undo()
        }

        if context.coordinator.lastRedoTrigger != redoTrigger {
            context.coordinator.lastRedoTrigger = redoTrigger
            uiView.undoManager?.redo()
        }

        if let range = searchTargetRange {
            let maxLen = (uiView.text as NSString).length
            if range.location >= 0 && range.location + range.length <= maxLen {
                uiView.selectedRange = range
                uiView.scrollRangeToVisible(range)
            }
            DispatchQueue.main.async { onSearchRangeHandled?() }
        }
    }

    final class Coordinator: NSObject, TextViewDelegate {
        var parent: ScritaCodeEditorView
        var isUpdatingFromEditor = false
        var lastUndoTrigger = 0
        var lastRedoTrigger = 0
        var lastThemeKey = ""

        init(_ parent: ScritaCodeEditorView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: TextView) {
            isUpdatingFromEditor = true
            parent.text = textView.text
            DispatchQueue.main.async {
                self.isUpdatingFromEditor = false
            }
        }
    }
}
