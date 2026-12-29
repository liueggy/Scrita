import SwiftUI
import UIKit
import WebKit
import ScritaCore

/// Renders fenced `mermaid` and `html` blocks returned by the AI assistant inline inside Studio chat.
/// Both renderers work 100% offline with zero external CDN requests and strict sandboxing.
struct AssistantEmbedCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let embed: AssistantEmbed
    let accent: Color

    @State private var showSource = false
    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: embed.kind == .mermaid ? "point.3.connected.trianglepath.dotted" : "safari")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(accent)
                Text(embed.kind == .mermaid ? "Mermaid 流程图" : "HTML 离线预览")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { showSource.toggle() }
                } label: {
                    Text(showSource ? "预览" : "源码")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    UIPasteboard.general.string = embed.source
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("复制源码")
            }

            if showSource {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(verbatim: embed.source)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(10)
                .background(ScritaTheme.canvasBackground(isDark: isDark), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                switch embed.kind {
                case .mermaid:
                    MermaidOfflineDiagramView(source: embed.source, accent: accent, isDark: isDark)
                case .html:
                    OfflineHTMLPreviewView(html: embed.source, isDark: isDark)
                        .frame(height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.6)
                        )
                }
            }
        }
        .padding(10)
        .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75)
        )
    }
}

/// Offline native Mermaid renderer for common `flowchart`/`graph` edges (`A --> B`) and `sequenceDiagram` steps.
private struct MermaidOfflineDiagramView: View {
    let source: String
    let accent: Color
    let isDark: Bool

    private struct Edge: Identifiable {
        let id: Int
        let from: String
        let label: String?
        let to: String
    }

    private var parsedEdges: [Edge] {
        var out: [Edge] = []
        let lines = source.components(separatedBy: "\n")
        for (idx, raw) in lines.enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("%%"),
                  !line.lowercased().hasPrefix("flowchart"),
                  !line.lowercased().hasPrefix("graph"),
                  !line.lowercased().hasPrefix("sequencediagram"),
                  !line.lowercased().hasPrefix("subgraph"),
                  line != "end" else { continue }
            for sep in ["-->", "->", "->>", "==>", "-.->"] {
                if let range = line.range(of: sep) {
                    let left = cleanLabel(String(line[..<range.lowerBound]))
                    var rightRaw = String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                    var edgeLabel: String?
                    if rightRaw.hasPrefix("|"), let endBar = rightRaw.dropFirst().firstIndex(of: "|") {
                        edgeLabel = String(rightRaw[rightRaw.index(after: rightRaw.startIndex)..<endBar]).trimmingCharacters(in: .whitespaces)
                        rightRaw = String(rightRaw[rightRaw.index(after: endBar)...]).trimmingCharacters(in: .whitespaces)
                    } else if let colonIdx = rightRaw.firstIndex(of: ":"), sep.contains(">>") {
                        edgeLabel = String(rightRaw[rightRaw.index(after: colonIdx)...]).trimmingCharacters(in: .whitespaces)
                        rightRaw = String(rightRaw[..<colonIdx]).trimmingCharacters(in: .whitespaces)
                    }
                    let right = cleanLabel(rightRaw)
                    if !left.isEmpty && !right.isEmpty {
                        out.append(Edge(id: idx, from: left, label: edgeLabel, to: right))
                    }
                    break
                }
            }
        }
        return Array(out.prefix(12))
    }

    private func cleanLabel(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let open = s.firstIndex(where: { $0 == "[" || $0 == "(" || $0 == "{" }),
           let close = s.lastIndex(where: { $0 == "]" || $0 == ")" || $0 == "}" }),
           close > open {
            s = String(s[s.index(after: open)..<close])
        }
        return s.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
    }

    var body: some View {
        let edges = parsedEdges
        if edges.isEmpty {
            Text(verbatim: source)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(edges) { edge in
                    HStack(spacing: 6) {
                        nodePill(edge.from)
                        VStack(spacing: 1) {
                            if let label = edge.label, !label.isEmpty {
                                Text(label)
                                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                                    .foregroundStyle(ScritaTheme.inkTertiary(isDark: isDark))
                                    .lineLimit(1)
                            }
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(accent)
                        }
                        nodePill(edge.to)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ScritaTheme.cardBackground(isDark: isDark), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.6)
            )
        }
    }

    private func nodePill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.6)
            )
            .lineLimit(1)
    }
}

/// Strictly sandboxed offline HTML preview (JS disabled, external requests blocked, ephemeral data store).
private struct OfflineHTMLPreviewView: UIViewRepresentable {
    let html: String
    let isDark: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        load(in: view)
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if context.coordinator.lastHTML != html || context.coordinator.lastIsDark != isDark {
            context.coordinator.lastHTML = html
            context.coordinator.lastIsDark = isDark
            load(in: uiView)
        }
    }

    private func load(in view: WKWebView) {
        let bg = isDark ? "#171715" : "#FFFFFF"
        let fg = isDark ? "#F5F3EE" : "#161615"
        let border = isDark ? "#2C2C27" : "#E1DBD0"
        let csp = "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; style-src 'unsafe-inline'; img-src data:;\">"
        let wrapped = """
        <!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">\(csp)
        <style>body{margin:12px;font-family:-apple-system,BlinkMacSystemFont,sans-serif;font-size:13px;background:\(bg);color:\(fg);line-height:1.45;}table{border-collapse:collapse;width:100%;}th,td{border:1px solid \(border);padding:5px 7px;text-align:left;}</style>
        </head><body>\(html)</body></html>
        """
        view.loadHTMLString(wrapped, baseURL: nil)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var lastHTML = ""
        var lastIsDark = false

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if action.navigationType == .other && action.request.url?.absoluteString == "about:blank" {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
            }
        }
    }
}
