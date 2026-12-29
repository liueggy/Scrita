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
    let editorBackgroundColor: UIColor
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
        self.lineNumberFont = .monospacedSystemFont(ofSize: max(10, cgSize - 1.5), weight: .regular)

        if isDark {
            self.textColor = highContrast ? .white : UIColor(hex: "#F3F1EC")
            let editorBg = highContrast ? UIColor.black : UIColor(hex: "#131311")
            let gutterBg = highContrast ? UIColor(hex: "#0A0A09") : UIColor(hex: "#191916")
            self.editorBackgroundColor = editorBg
            self.gutterBackgroundColor = gutterBg
            self.gutterHairlineColor = UIColor(hex: "#2C2C27")
            self.lineNumberColor = UIColor(hex: "#6D6A62")
            self.selectedLineBackgroundColor = UIColor.white.withAlphaComponent(0.055)
            self.selectedLinesLineNumberColor = UIColor(hex: "#F3F1EC")
            self.selectedLinesGutterBackgroundColor = gutterBg
            self.invisibleCharactersColor = UIColor.white.withAlphaComponent(0.16)
            self.pageGuideHairlineColor = UIColor.white.withAlphaComponent(0.08)
            self.pageGuideBackgroundColor = editorBg
            self.markedTextBackgroundColor = UIColor.white.withAlphaComponent(0.16)
        } else {
            self.textColor = highContrast ? UIColor(hex: "#0A0A09") : UIColor(hex: "#181816")
            let editorBg = highContrast ? UIColor.white : UIColor(hex: "#FCFBF7")
            let gutterBg = highContrast ? UIColor(hex: "#F5F4EF") : UIColor(hex: "#F3EFE6")
            self.editorBackgroundColor = editorBg
            self.gutterBackgroundColor = gutterBg
            self.gutterHairlineColor = UIColor(hex: "#E1DBD0")
            self.lineNumberColor = UIColor(hex: "#969084")
            self.selectedLineBackgroundColor = UIColor(hex: "#EBE6DA").withAlphaComponent(0.6)
            self.selectedLinesLineNumberColor = UIColor(hex: "#181816")
            self.selectedLinesGutterBackgroundColor = gutterBg
            self.invisibleCharactersColor = UIColor.black.withAlphaComponent(0.16)
            self.pageGuideHairlineColor = UIColor.black.withAlphaComponent(0.08)
            self.pageGuideBackgroundColor = editorBg
            self.markedTextBackgroundColor = UIColor.black.withAlphaComponent(0.08)
        }
    }

    func textColor(for highlightName: String) -> UIColor? {
        let base = highlightName.split(separator: ".").first.map(String.init) ?? highlightName
        switch base {
        case "comment":
            return isDark ? UIColor(hex: "#737067") : UIColor(hex: "#8C867A")
        case "keyword":
            return isDark ? UIColor(hex: "#FF6B6B") : UIColor(hex: "#C81E1E")
        case "string":
            return isDark ? UIColor(hex: "#6EE7B7") : UIColor(hex: "#047857")
        case "number":
            return isDark ? UIColor(hex: "#FCD34D") : UIColor(hex: "#B45309")
        case "function", "constructor":
            return isDark ? UIColor(hex: "#7DD3FC") : UIColor(hex: "#1D4ED8")
        case "type":
            return isDark ? UIColor(hex: "#C4B5FD") : UIColor(hex: "#4338CA")
        case "property":
            return isDark ? UIColor(hex: "#FDA4AF") : UIColor(hex: "#9F1239")
        case "constant":
            return isDark ? UIColor(hex: "#FBBF24") : UIColor(hex: "#B45309")
        case "operator":
            return isDark ? UIColor(hex: "#D6D3CB") : UIColor(hex: "#3F3D37")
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
        tv.textContainerInset = UIEdgeInsets(top: 12, left: 8, bottom: 20, right: 12)
        tv.lineHeightMultiplier = 1.3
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
        tv.backgroundColor = theme.editorBackgroundColor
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
            uiView.backgroundColor = theme.editorBackgroundColor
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
