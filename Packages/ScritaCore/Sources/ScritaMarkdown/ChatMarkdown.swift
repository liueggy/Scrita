import Foundation
import cmark_gfm
import cmark_gfm_extensions

/// A transient view of a message. No HTML is executed, no images are fetched,
/// and the parser's nodes never escape the lifetime of a single parse.
public struct ChatMarkdown: Equatable, Sendable {
    public struct Style: OptionSet, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }
        public static let strong = Self(rawValue: 1)
        public static let emphasis = Self(rawValue: 2)
        public static let strike = Self(rawValue: 4)
        public static let code = Self(rawValue: 8)
        public static let imageDescription = Self(rawValue: 16)
    }

    public struct Span: Equatable, Sendable {
        public let text: String
        public let style: Style
        public let link: URL?
    }

    public enum Marker: Equatable, Sendable {
        case bullet
        case number(Int)
        case checkbox(Bool)
    }

    public struct Item: Equatable, Sendable {
        public let marker: Marker
        public let content: [Block]
    }

    public enum Alignment: Equatable, Sendable { case leading, center, trailing }

    public struct Table: Equatable, Sendable {
        public let columns: [Alignment]
        /// GitHub-flavored Markdown tables always have a header in the first row.
        public let rows: [[[Span]]]
    }

    public enum Block: Equatable, Sendable {
        case paragraph([Span])
        case heading(Int, [Span])
        case code(language: String, text: String)
        case divider
        case quote([Block])
        case list([Item])
        case table(Table)
    }

    public let blocks: [Block]

    public init(_ source: String, streaming: Bool = false) {
        let parsed = Self.parse(source, streaming: streaming)
        // Some APIs wrap an entire reply in a markdown fence. Unwrap exactly
        // once, for display only. An example among other blocks stays literal.
        if parsed.count == 1, case .code(let language, let text) = parsed[0],
           ["md", "markdown"].contains(language.lowercased()) {
            blocks = Self.parse(text, streaming: streaming)
        } else {
            blocks = parsed
        }
    }

    public static func allowedLink(_ raw: String) -> URL? {
        guard let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.host?.isEmpty == false, url.user == nil, url.password == nil else { return nil }
        return url
    }
}

private extension ChatMarkdown {
    typealias Node = UnsafeMutablePointer<cmark_node>

    static func parse(_ source: String, streaming: Bool) -> [Block] {
        guard !source.isEmpty else { return [] }
        cmark_gfm_core_extensions_ensure_registered()
        guard let parser = cmark_parser_new(CMARK_OPT_VALIDATE_UTF8 | CMARK_OPT_STRIKETHROUGH_DOUBLE_TILDE) else {
            return [.paragraph([Span(text: source, style: [], link: nil)])]
        }
        defer { cmark_parser_free(parser) }
        for name in ["table", "strikethrough", "tasklist", "autolink"] {
            if let ext = cmark_find_syntax_extension(name) {
                cmark_parser_attach_syntax_extension(parser, ext)
            }
        }
        let input = streaming ? stableTail(source) : source
        let count = input.utf8.count
        input.withCString { cmark_parser_feed(parser, $0, count) }
        guard let root = cmark_parser_finish(parser) else { return [] }
        defer { cmark_node_free(root) }
        return children(root).map { block($0, depth: 0) }
    }

    /// Keep an unfinished emphasis/code delimiter out of the live text while
    /// waiting for the next chunk. Never modify a finished message.
    static func stableTail(_ text: String) -> String {
        guard let tail = text.split(separator: "\n", omittingEmptySubsequences: false).last,
              !tail.isEmpty, tail.utf8.count <= 4096 else { return text }
        let trimmed = tail.drop(while: { $0 == " " })
        guard !trimmed.hasPrefix("```"), !trimmed.hasPrefix("~~~") else { return text }
        if ["#", "##", "###", "####", "#####", "######", "*", "-", ">", "``"].contains(String(trimmed)) {
            return String(text.dropLast(tail.count))
        }
        // Only complete simple unmatched delimiters. CommonMark handles the
        // rest, including any literal stars inside a complete inline code span.
        var result = text
        if !tail.contains("\\") {
            if tail.filter({ $0 == "`" }).count % 2 == 1 {
                result.append("`")
            } else if !tail.contains("`"), tail.contains("**") {
                let parts = tail.components(separatedBy: "**")
                if parts.count.isMultiple(of: 2) {
                    if parts.last?.isEmpty == true { result.removeLast(2) }
                    else { result.append("**") }
                }
            }
        }
        return result
    }

    static func children(_ node: Node) -> [Node] {
        var result: [Node] = []
        var next = cmark_node_first_child(node)
        while let child = next {
            result.append(child)
            next = cmark_node_next(child)
        }
        return result
    }

    static func kind(_ node: Node) -> String {
        String(cString: cmark_node_get_type_string(node))
    }

    static func literal(_ node: Node) -> String {
        cmark_node_get_literal(node).map { String(cString: $0) } ?? ""
    }

    static func block(_ node: Node, depth: Int) -> Block {
        // Limit visual nesting. The inline reader uses an explicit stack and
        // keeps text readable even beyond a deeply nested quote or list.
        guard depth < 10 else { return .paragraph(spans(in: node)) }
        switch cmark_node_get_type(node) {
        case CMARK_NODE_HEADING:
            return .heading(Int(cmark_node_get_heading_level(node)), spans(in: node))
        case CMARK_NODE_THEMATIC_BREAK:
            return .divider
        case CMARK_NODE_PARAGRAPH:
            return .paragraph(spans(in: node))
        case CMARK_NODE_CODE_BLOCK, CMARK_NODE_HTML_BLOCK:
            var source = literal(node)
            if source.last == "\n" { source.removeLast() }
            let info = cmark_node_get_fence_info(node).map { String(cString: $0) } ?? ""
            let language = info.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
            return .code(language: cmark_node_get_type(node) == CMARK_NODE_HTML_BLOCK ? "html" : language, text: source)
        case CMARK_NODE_BLOCK_QUOTE:
            return .quote(children(node).map { block($0, depth: depth + 1) })
        case CMARK_NODE_LIST:
            let ordered = cmark_node_get_list_type(node) == CMARK_ORDERED_LIST
            let start = Int(cmark_node_get_list_start(node))
            return .list(children(node).enumerated().map { offset, item in
                let marker: Marker
                if kind(item) == "tasklist" {
                    marker = .checkbox(cmark_gfm_extensions_get_tasklist_item_checked(item))
                } else {
                    marker = ordered ? .number(start + offset) : .bullet
                }
                return Item(marker: marker, content: children(item).map { block($0, depth: depth + 1) })
            })
        default:
            guard kind(node) == "table" else { return .paragraph(spans(in: node)) }
            let n = Int(cmark_gfm_extensions_get_table_columns(node))
            let alignments = cmark_gfm_extensions_get_table_alignments(node)
            let columns = (0..<n).map { index -> Alignment in
                switch alignments?[index] {
                case UInt8(ascii: "c"): return .center
                case UInt8(ascii: "r"): return .trailing
                default: return .leading
                }
            }
            let rows = children(node).map { row in children(row).map { spans(in: $0) } }
            return .table(Table(columns: columns, rows: rows))
        }
    }

    static func spans(in node: Node) -> [Span] {
        typealias Entry = (Node, Style, URL?)
        var stack: [Entry] = [(node, [], nil)]
        var result: [Span] = []
        while let (part, inherited, destination) = stack.popLast() {
            var style = inherited
            var link = destination
            var value: String?
            switch cmark_node_get_type(part) {
            case CMARK_NODE_TEXT: value = literal(part)
            case CMARK_NODE_SOFTBREAK, CMARK_NODE_LINEBREAK: value = "\n"
            case CMARK_NODE_CODE, CMARK_NODE_CODE_BLOCK:
                style.insert(.code)
                value = literal(part)
            case CMARK_NODE_STRONG: style.insert(.strong)
            case CMARK_NODE_EMPH: style.insert(.emphasis)
            case CMARK_NODE_LINK:
                if let address = cmark_node_get_url(part) { link = allowedLink(String(cString: address)) }
            case CMARK_NODE_IMAGE:
                // Keep only the description. Markdown must never initiate a request.
                style.insert(.imageDescription)
                link = nil
                if cmark_node_first_child(part) == nil { value = "图片" }
            case CMARK_NODE_HTML_INLINE:
                let tag = literal(part)
                value = ["<br>", "<br/>", "<br />"].contains(tag.lowercased()) ? "\n" : tag
            default:
                if kind(part) == "strikethrough" { style.insert(.strike) }
            }
            if let value {
                if !value.isEmpty { result.append(Span(text: value, style: style, link: link)) }
            } else {
                var child = cmark_node_last_child(part)
                while let current = child {
                    stack.append((current, style, link))
                    child = cmark_node_previous(current)
                }
            }
        }
        return result
    }
}
