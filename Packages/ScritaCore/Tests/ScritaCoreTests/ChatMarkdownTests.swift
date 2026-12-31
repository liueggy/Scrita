import XCTest
import ScritaMarkdown
@testable import ScritaCore

final class ChatMarkdownTests: XCTestCase {
    typealias MD = ChatMarkdown

    private func paragraph(_ source: String, streaming: Bool = false, file: StaticString = #filePath, line: UInt = #line) -> [MD.Span] {
        let doc = MD(source, streaming: streaming)
        guard case let .paragraph(spans)? = doc.blocks.first else {
            XCTFail("Expected paragraph, got \(doc)", file: file, line: line)
            return []
        }
        return spans
    }

    func testMixedInlineStylesSoftBreakAndLiteralCode() {
        let spans = paragraph("**今日** · *晴* · ~~阵雨~~\n`a_b ** 2`，气温 **26°C**。")
        XCTAssertEqual(spans.map(\.text).joined(), "今日 · 晴 · 阵雨\na_b ** 2，气温 26°C。")
        XCTAssertEqual(spans.filter { $0.style.contains(.strong) }.map(\.text), ["今日", "26°C"])
        XCTAssertEqual(spans.first { $0.text == "晴" }?.style, .emphasis)
        XCTAssertEqual(spans.first { $0.text == "阵雨" }?.style, .strike)
        XCTAssertEqual(spans.first { $0.text == "a_b ** 2" }?.style, .code)
        XCTAssertEqual(paragraph("`**名字**`<br/>a\\*b").map(\.text).joined(), "**名字**\na*b")
    }

    func testChinesePunctuationDoesNotExposeDelimitersOrReverseEmphasis() {
        let cases: [(String, String, [String])] = [
            ("**重点：**请先预览。", "重点：请先预览。", ["重点："]),
            ("先**「查看」**设置，点**（刷新）**看看。", "先「查看」设置，点（刷新）看看。", ["「查看」", "（刷新）"]),
            ("**提醒：**都要**记得：**带伞。", "提醒：都要记得：带伞。", ["提醒：", "记得："]),
            ("请用**「深色模式」**，支持**夜间**切换。", "请用「深色模式」，支持夜间切换。", ["「深色模式」", "夜间"]),
            ("点**按钮（推荐）**继续。如果**失败**请重试。", "点按钮（推荐）继续。如果失败请重试。", ["按钮（推荐）", "失败"]),
            ("标题：**建议**，注意空格。", "标题：建议，注意空格。", ["建议"]),
            ("**模式：**iOS 17", "模式：iOS 17", ["模式："])
        ]
        for (raw, expected, bold) in cases {
            for live in [false, true] {
                let spans = paragraph(raw, streaming: live)
                XCTAssertEqual(spans.map(\.text).joined(), expected, raw)
                XCTAssertEqual(spans.filter { $0.style.contains(.strong) }.map(\.text), bold, raw)
            }
        }
        let special = "`**重点：**请先预览` 和 \\*\\*「示例」\\*\\*。"
        XCTAssertEqual(paragraph(special).map(\.text).joined(), "**重点：**请先预览 和 **「示例」**。")
        XCTAssertEqual(paragraph("原有\u{2060}连接符\u{E001}").first?.text, "原有\u{2060}连接符\u{E001}")
    }

    func testStreamingNeverInventsCharactersInCode() {
        for lang in ["swift", "python", "example", "json"] {
            for line in ["let v = \"**\"", "#", "**重点：**请先预览。", "`", "let a = `foo", "``", "*", "###"] {
                let input = "```" + lang + "\n" + line
                XCTAssertEqual(MD(input, streaming: true).blocks, [.code(language: lang, text: line)])
                XCTAssertEqual(MD(input + "\n```", streaming: true).blocks, [.code(language: lang, text: line)])
            }
        }
        XCTAssertEqual(MD("> ```text\n> x`", streaming: true), MD("> ```text\n> x`"))
        XCTAssertEqual(MD("    let x = `", streaming: true), MD("    let x = `"))
        XCTAssertEqual(MD("````md\n```swift\nx`", streaming: true).blocks, [.code(language: "swift", text: "x`")])
        XCTAssertEqual(paragraph("正在 **生成*", streaming: true).map(\.text).joined(), "正在 生成")
        XCTAssertEqual(paragraph("正在 **生成*", streaming: true).last?.style, .strong)
        XCTAssertEqual(paragraph("请先打开 `**示例**`", streaming: true).last?.text, "**示例**")
    }

    func testStructureMarkersAndNestedLists() {
        let doc = MD("""
        ## 建议

        > 先备份

        3. 标题
           - 改颜色
        4. 布局

        ---

        - [x] 锁屏
        - [ ] 桌面
        """)
        guard doc.blocks.count == 5, case .heading(2, let title) = doc.blocks[0],
              case .quote(let quote) = doc.blocks[1],
              case .list(let items) = doc.blocks[2],
              case .list(let todo) = doc.blocks[4] else { return XCTFail("\(doc)") }
        XCTAssertEqual(title.first?.text, "建议")
        XCTAssertEqual(quote, MD("先备份").blocks)
        XCTAssertEqual(items.map(\.marker), [.number(3), .number(4)])
        guard case .list(let sub)? = items.first?.content.last else { return XCTFail("Missing sublist") }
        XCTAssertEqual(sub.first?.marker, .bullet)
        XCTAssertEqual(doc.blocks[3], .divider)
        XCTAssertEqual(todo.map(\.marker), [.checkbox(true), .checkbox(false)])
    }

    func testTableAlignmentAndEscapedSeparators() {
        let input = "| 名称 | 数值 | 状态 |\r\n|:---|---:|:--:|\r\n| A\\|B | **34** | `on` |"
        guard case .table(let table)? = MD(input).blocks.first else { return XCTFail() }
        XCTAssertEqual(table.columns, [.leading, .trailing, .center])
        XCTAssertEqual(table.rows.count, 2)
        XCTAssertEqual(table.rows.last?.first?.map(\.text).joined(), "A|B")
        XCTAssertEqual(table.rows[1][1].first?.style, .strong)
        XCTAssertEqual(table.rows[1][2].first?.style, .code)
    }

    func testCodeExamplesNeverExecuteAndKeepSpacing() {
        let text = "  let a = `**x**`;\nconsole.log(a);"
        XCTAssertEqual(MD("```js\n" + text + "\n```").blocks, [.code(language: "js", text: text)])
        XCTAssertEqual(MD("~~~swift format\n  **x**\n~~~").blocks, [.code(language: "swift", text: "  **x**")])
        XCTAssertEqual(MD("<script>alert('no')</script>").blocks, [.code(language: "html", text: "<script>alert('no')</script>")])
        let example = MD("示例\n\n```md\n## 标题\n```")
        XCTAssertEqual(example.blocks.last, .code(language: "md", text: "## 标题"))
    }

    func testMarkdownEnvelopeIncludingPartialResponse() {
        let raw = "## 主题\n\n1. **紧凑布局**"
        for lang in ["md", "markdown", "Markdown"] {
            let wrapped = "```" + lang + "\r\n" + raw
            XCTAssertEqual(MD(wrapped + "\n```"), MD(raw))
            XCTAssertEqual(MD(wrapped, streaming: true), MD(raw))
        }
        XCTAssertEqual(paragraph("正在**生成", streaming: true).last?.style, .strong)
        XCTAssertEqual(paragraph("先用 `foo", streaming: true).last?.style, .code)
        XCTAssertEqual(paragraph("原样保留 **未结束").map(\.text).joined(), "原样保留 **未结束")
    }

    func testIncompleteDestinationDoesNotExposeAURLOrAnAction() {
        let raw = "请按[帮助](https://example.org/path)"
        for end in raw.indices where end > raw.firstIndex(of: "(")! {
            let partial = paragraph(String(raw[..<end]), streaming: true)
            XCTAssertEqual(partial.map(\.text).joined(), "请按帮助")
            XCTAssertTrue(partial.compactMap(\.link).isEmpty)
        }
        XCTAssertEqual(paragraph(raw, streaming: true).last?.link?.absoluteString, "https://example.org/path")
        XCTAssertEqual(paragraph("`[帮助](https://example.org`", streaming: true).last?.text, "[帮助](https://example.org")
        XCTAssertEqual(paragraph("测试[示例](缺少括号").first?.text, "测试[示例](缺少括号")
    }

    func testLongerClosersCanFinishExamplesButNeverAuthorizeEdits() {
        let body = "const w = new ListWidget();\nScript.setWidget(w);"
        let edit = AssistantReply("```js\n\(body)\n````")
        XCTAssertTrue(edit.hasOpenFence)
        XCTAssertNil(edit.applying(to: "before"))
        let card = AssistantReply("```scrita-ui\n{\"title\":\"选一个\",\"choices\":[\"A\",\"B\"]}\n````")
        XCTAssertNil(card.card)
        let code = AssistantReply("````example\n\(body)\n`````")
        XCTAssertFalse(code.hasOpenFence)
        XCTAssertEqual(MD(code.stream.proseText).blocks, [.code(language: "example", text: body)])
        XCTAssertNil(code.applying(to: "before"))
    }

    func testOnlyWebLinksAndAltTextAreEmitted() {
        let parsed = paragraph("[网页](https://example.org/a?q=ok) [脚本](javascript:run) [文档](file:///tmp/a) [隐藏](https://user:secret@example.org) ![参考](https://img.invalid/one)")
        XCTAssertEqual(parsed.compactMap(\.link).map(\.absoluteString), ["https://example.org/a?q=ok"])
        XCTAssertEqual(parsed.last?.text, "参考")
        XCTAssertEqual(parsed.last?.style, .imageDescription)
        XCTAssertNil(parsed.last?.link)
        for link in ["scrita://run/a", "data:text/html,ok", "scriptable:///run/test", "//example.org", "mailto:test@example.com"] {
            XCTAssertNil(MD.allowedLink(link))
        }
    }

    func testSSEInputAndPersistedMessagesShareOneRenderingPath() throws {
        var chat = ChatStreamAccumulator()
        var updates = [AIChatStreamSnapshot]()
        let lines = [
            #"data: {"choices":[{"delta":{"reasoning_content":"**比较尺寸**，再决定版式。"}}]}"#,
            ###"data: {"choices":[{"delta":{"content":"## 锁屏组件\n\n**重点：**先**预览"}}]}"###,
            #"data: {"choices":[{"delta":{"content":"**。\n\n| 形状 | 内容 |\n|---|---|\n| 圆形 | 进度 |"}}]}"#,
            #"data: {"choices":[{"delta":{"content":"\n\n```example\nlet x = '**示例**';\n```"},"finish_reason":"stop"}]}"#,
            "data: [DONE]"
        ]
        for line in lines { try chat.push(line) { updates.append($0) } }
        let reply = try chat.finish { updates.append($0) }
        let first = try XCTUnwrap(updates.first(where: { !$0.contentText.isEmpty }))
        XCTAssertEqual(first.reasoningText, "**比较尺寸**，再决定版式。")
        let partial = MD(AssistantReply(first.contentText).stream.proseText, streaming: true)
        guard case .heading(2, let heading) = partial.blocks.first,
              case .paragraph(let details) = partial.blocks.last else { return XCTFail() }
        XCTAssertEqual(heading.first?.text, "锁屏组件")
        XCTAssertEqual(details.map(\.text).joined(), "重点：先预览")
        XCTAssertEqual(details.filter { $0.style.contains(.strong) }.map(\.text), ["重点：", "预览"])
        let message = ChatMessage(role: .assistant, text: AssistantReply(reply.content).displayText(applied: false),
                                  reasoningText: reply.reasoningText)
        let saved = try JSONDecoder().decode(ChatMessage.self, from: JSONEncoder().encode(message))
        let final = MD(saved.text)
        XCTAssertTrue(saved.text.contains("**重点：**先**预览**。"))
        XCTAssertEqual(saved.reasoningText, first.reasoningText)
        XCTAssertEqual(final, MD(AssistantReply(try XCTUnwrap(updates.last).contentText).stream.proseText, streaming: true))
        guard final.blocks.count == 4, case .table(let table) = final.blocks[2] else { return XCTFail() }
        XCTAssertEqual(table.rows.count, 2)
        XCTAssertEqual(final.blocks.last, .code(language: "example", text: "let x = '**示例**';"))
    }

    func testNoStateBleedAcrossRepeatedAndConcurrentParses() async {
        let raw = "# 标题\n\n- [x] 完成\n\n> [链接](https://example.org)\n\n| A | B |\n|---|---|\n|1|2|"
        let result = MD(raw)
        await withTaskGroup(of: MD.self) { group in
            for _ in 0..<120 { group.addTask { MD(raw) } }
            for await doc in group { XCTAssertEqual(doc, result) }
        }
        XCTAssertTrue(MD("").blocks.isEmpty)
        XCTAssertEqual(paragraph("A 👩🏽‍💻 \u{0000} B").map(\.text).joined(), "A 👩🏽‍💻 � B")
    }

    func testFencedReplyStreamsExamplesAndKeepsControlBlocksSeparate() {
        let raw = "## 使用方法\n\n```swift\nlet total = 42\n```"
        let reply = AssistantReply(raw + "\n```scrita-ui\n{\"title\":\"布局\",\"choices\":[\"圆形\",\"矩形\"]}\n```")
        XCTAssertEqual(reply.card?.title, "布局")
        XCTAssertEqual(reply.stream.proseText, raw)
        XCTAssertNil(reply.stream.codeLineCount)
        XCTAssertNil(reply.applying(to: "existing"))
        XCTAssertEqual(reply.displayText(applied: false), raw)
        XCTAssertEqual(MD(reply.stream.proseText).blocks.last, .code(language: "swift", text: "let total = 42"))
        let wrapped = AssistantReply("```markdown\n## 开始\n**输入**")
        XCTAssertNil(wrapped.stream.codeLineCount)
        XCTAssertEqual(MD(wrapped.stream.proseText), MD("## 开始\n**输入**"))
        XCTAssertEqual(MD(wrapped.displayText(applied: false)), MD("## 开始\n**输入**"))
    }

    func testNestedMarkdownExamplesCannotRunOrSurfaceToolCards() {
        let edit = "```js\nconst w = new ListWidget();\nScript.setWidget(w);\n```"
        let card = "```scrita-ui\n{\"title\":\"布局\",\"choices\":[\"圆形\",\"矩形\"]}\n```"
        for marker in ["````", "~~~"] {
            let raw = "\(marker)markdown\n# 仅作示例\n\(edit)\n\(card)\n\(marker)"
            let reply = AssistantReply(raw)
            XCTAssertFalse(reply.hasOpenFence)
            XCTAssertFalse(reply.hasCardFence)
            XCTAssertNil(reply.card)
            XCTAssertNil(reply.applying(to: "draft"))
            XCTAssertEqual(reply.displayText(applied: false), raw)
            XCTAssertEqual(MD(reply.stream.proseText).blocks.count, 3)
        }
        let mixed = AssistantReply("```json\n{\"rate\":42}\n```\n" + edit)
        XCTAssertNotNil(mixed.applying(to: "old"))
        XCTAssertEqual(mixed.displayText(applied: true), "```json\n{\"rate\":42}\n```")
        XCTAssertFalse(mixed.stream.proseText.contains("Script.setWidget"))
    }
}
