import SwiftUI
import UIKit
import ScritaMarkdown

/// One native rendering path for saved messages, the live answer and reasoning.
/// Keep the original string on ChatMessage for editing, copying and model history.
struct ChatMarkdownView: View, Equatable {
    enum Tone: Equatable { case answer, prompt, reasoning }
    let source: String
    let accent: Color
    var tone: Tone = .answer
    var streaming = false

    var body: some View {
        // Equatable isolates the parser from unrelated changes to the editor,
        // voice meter, generation clock and the other messages in the transcript.
        MarkdownBlocks(blocks: ChatMarkdown(source, streaming: streaming).blocks, tone: tone, accent: accent)
            .tint(accent)
            .textSelection(.enabled)
            .environment(\.openURL, OpenURLAction { url in
                ChatMarkdown.allowedLink(url.absoluteString) == nil ? .discarded : .systemAction
            })
    }
}

private struct MarkdownBlocks: View {
    let blocks: [ChatMarkdown.Block]
    let tone: ChatMarkdownView.Tone
    let accent: Color
    var depth = 0

    private var compact: Bool { tone == .reasoning }
    private var spacing: CGFloat { depth > 0 || compact ? 5 : 10 }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(blocks.indices, id: \.self) { index in
                MarkdownBlockView(block: blocks[index], tone: tone, accent: accent, depth: depth)
                    .equatable()
            }
        }
    }
}

/// Only the unfinished block normally changes between adjacent stream updates.
private struct MarkdownBlockView: View, Equatable {
    let block: ChatMarkdown.Block
    let tone: ChatMarkdownView.Tone
    let accent: Color
    let depth: Int
    private var compact: Bool { tone == .reasoning }
    private var bodyFont: Font { compact ? .footnote : .subheadline }

    @ViewBuilder var body: some View {
        switch block {
        case .paragraph(let spans):
            inline(spans, font: bodyFont)
        case .heading(let level, let spans):
            inline(spans, font: headingFont(level))
                .accessibilityAddTraits(.isHeader)
        case .divider:
            Rectangle().fill(.foreground.opacity(0.15)).frame(height: 1)
                .accessibilityHidden(true)
        case .quote(let children):
            nested(children)
                .padding(.leading, 12)
                .padding(.vertical, 3)
                .overlay(alignment: .leading) {
                    Capsule().fill(accent.opacity(0.55)).frame(width: 3)
                }
        case .list(let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(items.indices, id: \.self) { index in
                    let item = items[index]
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        marker(item.marker)
                            .font(bodyFont.weight(.medium))
                            .foregroundStyle(accent)
                        nested(item.content)
                    }
                }
            }
        case .code(let language, let text):
            MarkdownCodeBlock(language: language, source: text, compact: compact)
        case .table(let table):
            tableView(table)
        }
    }

    private func nested(_ children: [ChatMarkdown.Block]) -> MarkdownBlocks {
        MarkdownBlocks(blocks: children, tone: tone, accent: accent, depth: depth + 1)
    }

    @ViewBuilder private func marker(_ type: ChatMarkdown.Marker) -> some View {
        switch type {
        case .bullet: Text("•").accessibilityHidden(true)
        case .number(let value): Text("\(value).").monospacedDigit()
        case .checkbox(let checked):
            Image(systemName: checked ? "checkmark.square.fill" : "square")
                .accessibilityLabel(checked ? "已完成" : "未完成")
        }
    }

    private func headingFont(_ level: Int) -> Font {
        if compact { return .subheadline.bold() }
        switch level {
        case 1: return .title3.bold()
        case 2: return .headline
        default: return .subheadline.bold()
        }
    }

    private func inline(_ spans: [ChatMarkdown.Span], font: Font) -> some View {
        MarkdownText(spans: spans, font: font, accent: accent, links: true)
            .lineSpacing(compact ? 2 : 3)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func tableView(_ table: ChatMarkdown.Table) -> some View {
        ScrollView(.horizontal) {
            Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                ForEach(table.rows.indices, id: \.self) { row in
                    GridRow(alignment: .top) {
                        ForEach(table.rows[row].indices, id: \.self) { column in
                            let alignment = table.columns[column]
                            inline(table.rows[row][column], font: row == 0 ? .footnote.bold() : .footnote)
                                .multilineTextAlignment(alignment == .trailing ? .trailing : (alignment == .center ? .center : .leading))
                                .frame(minWidth: 54, maxWidth: 210, alignment: alignment == .trailing ? .trailing : (alignment == .center ? .center : .leading))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .gridCellAnchor(alignment == .trailing ? .trailing : (alignment == .center ? .center : .leading))
                                .accessibilityAddTraits(row == 0 ? .isHeader : [])
                        }
                    }
                    .background(accent.opacity(row == 0 ? 0.10 : (row.isMultiple(of: 2) ? 0.04 : 0)))
                    if row + 1 < table.rows.count {
                        Divider().gridCellUnsizedAxes(.horizontal)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.foreground.opacity(0.12)))
            .padding(.bottom, 2)
        }
    }
}

/// A choice may have inline formatting, but tapping it must only select it.
/// Rendering a label never changes the underlying option or activates a URL.
struct ChatOptionLabel: View, Equatable {
    let source: String
    let font: Font
    let accent: Color

    var body: some View {
        switch ChatMarkdown(source).blocks.first {
        case .paragraph(let spans), .heading(_, let spans):
            MarkdownText(spans: spans, font: font, accent: accent, links: false)
        default:
            Text(verbatim: source).font(font)
        }
    }
}

private struct MarkdownText: View {
    let spans: [ChatMarkdown.Span]
    let font: Font
    let accent: Color
    let links: Bool

    private var attributed: AttributedString {
        var result = AttributedString()
        var inImage = false
        for span in spans {
            var run = AttributedString(span.text)
            var face = font
            if span.style.contains(.strong) { face = face.bold() }
            if span.style.contains(.emphasis) { face = face.italic() }
            if span.style.contains(.code) {
                face = face.monospaced()
                run.backgroundColor = accent.opacity(0.12)
            }
            if span.style.contains(.strike) { run.inlinePresentationIntent = .strikethrough }
            if span.style.contains(.imageDescription) {
                face = face.italic()
                if !inImage { result.append(AttributedString("▧ ")) }
            }
            inImage = span.style.contains(.imageDescription)
            if links, !inImage, let link = span.link {
                run.link = link
                run.foregroundColor = accent
                run.underlineStyle = Text.LineStyle(pattern: .solid)
            }
            run.font = face
            result.append(run)
        }
        return result
    }

    var body: some View { Text(attributed) }
}

private struct MarkdownCodeBlock: View {
    let language: String
    let source: String
    let compact: Bool
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(verbatim: language.isEmpty ? "代码" : language)
                    .font(.caption.monospaced().weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Button {
                    UIPasteboard.general.string = source
                    copied = true
                } label: {
                    Label(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.medium))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(copied ? "代码已复制" : "复制代码")
                .accessibilityIdentifier("chat.copyCode")
                .task(id: copied) {
                    guard copied else { return }
                    try? await Task.sleep(for: .seconds(2.5))
                    if !Task.isCancelled { copied = false }
                }
            }
            .padding(.horizontal, 12)
            .background(.foreground.opacity(0.05))
            ScrollView(.horizontal) {
                Text(verbatim: source)
                    .font(compact ? .caption.monospaced() : .footnote.monospaced())
                    .lineSpacing(3)
                    .fixedSize()
                    .padding(12)
            }
        }
        .background(.foreground.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
