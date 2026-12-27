import XCTest
@testable import ScritaCore

final class AssistantUITests: XCTestCase {
    private let cardText = """
    ```scrita-ui
    {"title":"优先显示什么？","choices":["  电量  ","电量","实时汇率","日程"],"multiple":true,"actions":["inline","inline","preview","fetch","settings"],"reference":"session-login"}
    ```
    """
    private let js = """
    ```javascript
    const w = new ListWidget();
    Script.setWidget(w);
    ```
    """

    func testSelectionIsOrderedAndDraftCanBeEdited() throws {
        let parsed = AssistantReply(cardText)
        let card = try XCTUnwrap(parsed.card)
        XCTAssertEqual(card.choices, ["电量", "实时汇率", "日程"])
        XCTAssertEqual(card.actions, [.inline, .preview, .settings])
        XCTAssertEqual(card.document?.id, "session-login")
        XCTAssertNil(card.reply(selected: ["未知"], note: " \n "))
        XCTAssertEqual(card.reply(selected: ["日程", "电量", "未知"], note: " 深色 "),
                       "关于「优先显示什么？」，我的选择是电量、日程、深色。请按此方向继续。")
        let one = AssistantCard(title: "布局", choices: ["圆", "矩"])
        XCTAssertEqual(one.reply(selected: ["矩", "圆"], note: ""), "关于「布局」，我的选择是圆。请按此方向继续。")
        XCTAssertEqual(one.reply(selected: [], note: "行"), "关于「布局」，我的选择是行。请按此方向继续。")
        XCTAssertEqual(parsed.displayText(applied: false), card.title)
        XCTAssertNil(parsed.applying(to: "before"))
    }

    func testStreamingCardNeverLeaksJSONOrTriggersCode() {
        let prefix = "可以先选择锁屏信息。\n"
        for index in cardText.indices where index >= cardText.index(cardText.startIndex, offsetBy: 3) {
            let partial = AssistantReply(prefix + cardText[..<index])
            XCTAssertNil(partial.applying(to: "old"))
            XCTAssertNil(partial.card)
            XCTAssertEqual(partial.stream.proseText, "可以先选择锁屏信息。")
        }
        let finished = AssistantReply(prefix + cardText)
        XCTAssertNotNil(finished.card)
        XCTAssertEqual(finished.stream.proseText, "可以先选择锁屏信息。")
        XCTAssertNil(finished.stream.codeLineCount)
        XCTAssertFalse(finished.hasOpenFence)
    }

    func testCardAndCodeCanArriveInEitherOrder() throws {
        for text in [js + "\n" + cardText, cardText + "\n" + js] {
            let reply = AssistantReply(("说明🤗\n" + text + "\n继续。").replacingOccurrences(of: "\n", with: "\r\n"))
            XCTAssertEqual(reply.card?.choices.count, 3)
            XCTAssertFalse(reply.body.contains("session-login"))
            let change = try XCTUnwrap(reply.applying(to: "old"))
            XCTAssertEqual(change.mode, "full")
            XCTAssertEqual(change.code, "const w = new ListWidget();\nScript.setWidget(w);")
            XCTAssertEqual(reply.displayText(applied: true), "说明🤗\n继续。")
            XCTAssertTrue(reply.stream.isCodeFenceClosed)
            XCTAssertEqual(reply.stream.codeLineCount, 3)
        }
    }

    func testUntrustedAndOversizedCardsFallBackToText() {
        for json in [
            #"{"title":"请登录","actions":["openURL","run","login","fetch"],"reference":"https://example.org"}"#,
            #"{"title":"选择","choices":["A","A"]}"#,
            #"{"title":"选择","choices":["A","B","C","D","E","F"]}"#,
            #"{"title":"多选","choices":[7,0]}"#,
            #"{"title":"A","actions":["preview","requests","matrix","preflight","settings"]}"#,
            #"{"title":"A","actions":["preview"],"extra":""# + String(repeating: "a", count: 8192) + "\"}",
            "const w = new ListWidget(); Script.setWidget(w);",
            "{"
        ] {
            let reply = AssistantReply("好的\n```scrita-ui\n" + json + "\n```")
            XCTAssertNil(reply.card)
            XCTAssertNil(reply.applying(to: "original"))
            XCTAssertTrue(reply.displayText(applied: false).contains("选项未能解析"))
            XCTAssertEqual(reply.stream.proseText, "好的")
        }
    }

    func testAmbiguousOrUnfinishedRepliesLeaveCodeAlone() {
        for text in [
            "如何调用 Script.setWidget(w)？",
            "使用示例\nconst w = new ListWidget(); Script.setWidget(w);",
            "```json\n{}\n```\n这只是解释。\n```json\n{}\n```",
            "```\n{\"x\":1}\n```",
            String(js.dropLast()), js + "\n" + js, js + "\n```scrita-ui\n{\"title\":",
            "```patch\n<<<\nbefore\n===\nafter\n>>>\n<<<\nmore\n```",
            "```patch\n<<<\nmissing\n===\nafter\n>>>\n```"
        ] {
            XCTAssertNil(AssistantReply(text).applying(to: "before"))
            XCTAssertNil(ScriptableCodeExtractor.applyAIResponse(text, to: "before"))
        }
        let plain = "const w = new ListWidget(); Script.setWidget(w);"
        XCTAssertEqual(AssistantReply(plain).applying(to: "before")?.code, plain)
        let patch = "```patch\n<<<\nbefore\n===\nafter\n>>>\n```"
        XCTAssertEqual(AssistantReply(patch + "\n" + cardText).applying(to: "before")?.code, "after")
    }

    func testChatHistoryPreservesValidCardsAndToleratesOldOrBrokenOnes() throws {
        var message = ChatMessage(role: .assistant, text: "请选择")
        message.card = try XCTUnwrap(AssistantReply(cardText).card)
        let saved = try JSONEncoder().encode(message)
        let restored = try JSONDecoder().decode(ChatMessage.self, from: saved)
        XCTAssertEqual(restored, message)
        for text in [#"{"role":"assistant","text":"旧版内容"}"#,
                     #"{"role":"assistant","text":"旧版内容","card":{"actions":["run"]}}"#] {
            let decoded = try JSONDecoder().decode(ChatMessage.self, from: Data(text.utf8))
            XCTAssertEqual(decoded.text, "旧版内容")
            XCTAssertNil(decoded.card)
        }
    }

    func testToolDiscoveryAndReferenceAreGroundedInTheLocalCatalog() throws {
        let prompt = ScriptablePromptBuilder.systemPrompt(extra: "", currentCode: WidgetTemplates.kit, targetFamily: .accessoryInline)
        for action in StudioAction.allCases { XCTAssertTrue(prompt.contains("\(action.id)=\(action.label)")) }
        for doc in ScriptableAPIDocItem.all { XCTAssertTrue(prompt.contains(doc.id)) }
        XCTAssertEqual(Set(StudioAction.allCases.compactMap(\.family)), Set(WidgetFamily.lockScreenChoices))
        XCTAssertTrue(prompt.contains("accessoryInline 240x28"))
        XCTAssertTrue(prompt.contains("lockSummary("))
        XCTAssertTrue(prompt.contains("scrita-ui"))

        var message = ChatMessage(role: .assistant, text: "请确认")
        message.card = try XCTUnwrap(AssistantReply(cardText).card)
        let history = [ChatMessage(role: .user, text: "如何登录"), message, ChatMessage(role: .user, text: "继续")]
        func contents(_ messages: [ChatMessage]) throws -> String {
            let body = try OpenAICompatibleClient.buildChatBody(model: "test", systemPrompt: "prompt",
                                                                 messages: messages, temperature: 0.5, stream: true)
            let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            let items = try XCTUnwrap(obj["messages"] as? [[String: String]])
            return items.compactMap { $0["content"] }.joined(separator: "\n")
        }
        let text = try contents(history)
        XCTAssertTrue(text.contains("电量 / 实时汇率 / 日程"))
        XCTAssertTrue(text.contains("a.addSecureTextField"))
        XCTAssertFalse(text.contains("fetch"))
        let next = try contents(history + [ChatMessage(role: .assistant, text: "好"), ChatMessage(role: .user, text: "重新设计")])
        XCTAssertFalse(next.contains("a.addSecureTextField"))
    }

    func testSummaryExcludesExceptionLogsAndFreeFormDiagnosticText() {
        let secret = "https://private.example/path?key=SECRET"
        let diagnostic = ScriptableDiagnostic(id: "net-unwrapped", severity: .warning, title: secret, suggestion: secret, line: 10)
        let result = RuntimeExecutionResult(logs: [RuntimeLogEntry(level: .error, timestamp: "", message: secret)],
                                            errorMessage: secret, errorLine: 41)
        let summary = AssistantTools.summary(family: .accessoryCircular, diagnostics: [diagnostic], result: result,
                                             statuses: [201, 200, 204, 0, 401, 403], network: false, dialogs: true, interactions: true)
        XCTAssertTrue(summary.contains("accessoryCircular"))
        XCTAssertTrue(summary.contains("net-unwrapped@L10"))
        XCTAssertTrue(summary.contains("L41"))
        XCTAssertTrue(summary.contains("200, 204, 未完成, 401, 403"))
        XCTAssertFalse(summary.contains("201"))
        XCTAssertFalse(summary.contains("SECRET"))
    }

    func testPreflightUsesUTF16OffsetsWithEmoji() {
        let text = String(repeating: "🤗", count: 150) + "\nconst c = new DrawContext();\nc.size = new Size(800, 200);"
        let issue = ScriptableLinter.analyze(code: text).first { $0.id.hasPrefix("drawctx-oversize") }
        XCTAssertEqual(issue?.line, 3)
    }

    func testWholeTemplatesReachBothPromptModes() {
        for template in WidgetTemplates.allTemplates {
            let system = ScriptablePromptBuilder.systemPrompt(extra: "", currentCode: template.code, tokenSaver: false)
            XCTAssertTrue(system.contains(template.code.trimmingCharacters(in: .whitespacesAndNewlines)), template.name)
            XCTAssertFalse(system.contains(ScriptablePromptBuilder.omittedSource))
            let compact = ScriptablePromptBuilder.systemPrompt(extra: "", currentCode: template.code, tokenSaver: true)
            XCTAssertTrue(compact.contains("await show(w);"))
            XCTAssertTrue(compact.contains("lockSummary("))
            XCTAssertFalse(compact.contains("const GH ="))
        }
        let login = ScriptablePromptBuilder.systemPrompt(extra: "", currentCode: WidgetTemplates.accountCode, tokenSaver: true)
        XCTAssertTrue(login.contains("api.github.com/user"))
        XCTAssertTrue(login.contains("addSecureTextField"))
        XCTAssertTrue(login.contains("controls.addToggle"))
        let repair = ScriptablePromptBuilder.errorRepairPrompt(
            code: WidgetTemplates.accountCode, errorMessage: "status", errorLine: 42, family: .medium,
            recentLogs: [], includeLogs: false, includeCode: false
        )
        XCTAssertTrue(repair.contains("42"))
        XCTAssertFalse(repair.contains("api.github.com"))
    }

    func testLongSourceOmissionsAndExamplesCannotOverwriteProjects() {
        let code = "const start = 1;\n" + String(repeating: "const a = 0;\n", count: 2000) + "Script.complete();"
        let truncated = ScriptablePromptBuilder.sourceExcerpt(code, tokenSaver: false)
        XCTAssertTrue(truncated.hasPrefix("const start"))
        XCTAssertTrue(truncated.contains(ScriptablePromptBuilder.omittedSource))
        XCTAssertTrue(truncated.hasSuffix("Script.complete();"))
        XCTAssertNil(AssistantReply("```javascript\n" + truncated + "\n```").applying(to: code))
        for snippet in ["const req = new Request(url);", "w.addText('标题');", "// Script.setWidget(w);"] {
            let reply = AssistantReply("示例\n```js\n" + snippet + "\n```")
            XCTAssertNil(reply.applying(to: code))
            XCTAssertTrue(reply.displayText(applied: false).contains(snippet))
        }
    }

    func testSummaryOnlyReportsRecognizedDiagnosticIdentifiers() {
        let diagnostic = ScriptableDiagnostic(id: "token=SECRET", severity: .error, title: "", suggestion: "", line: 5)
        let code = "window.x;\nfetch(url);\nnew DrawContext();\nconst area = new Size(1000, 800);"
        let summary = AssistantTools.summary(family: .medium, diagnostics: [diagnostic] + ScriptableLinter.analyze(code: code),
                                             result: nil, statuses: [], network: false, dialogs: false, interactions: false)
        XCTAssertFalse(summary.contains("SECRET"))
        XCTAssertTrue(summary.contains("error@L5"))
        XCTAssertTrue(summary.contains("dom-window.-0@L1"))
        XCTAssertTrue(summary.contains("dom-fetch(-1@L2"))
    }

    func testLockScreenAdvisoriesInspectTheTreeWithoutCopyingData() {
        let old = RenderedWidget(children: [
            .stack(WidgetStackNode(layout: "vertical", children: [
                .text(.init(text: "private account")),
                .text(.init(text: "private " + String(repeating: "W", count: 50))),
                .image(.init(imageSize: .init(width: 240, height: 60)))
            ]))
        ])
        let issues = ScriptableLinter.lockScreenDiagnostics(widget: old, family: .accessoryCircular)
        XCTAssertEqual(issues.map(\.id), ["lock-density", "lock-overflow", "lock-no-action"])
        XCTAssertFalse(issues.contains { $0.title.contains("private") || $0.suggestion.contains("private") })
        XCTAssertTrue(ScriptableLinter.lockScreenDiagnostics(widget: old, family: .medium).isEmpty)
        let empty = ScriptableLinter.lockScreenDiagnostics(widget: RenderedWidget(), family: .accessoryInline)
        XCTAssertEqual(empty.map(\.id), ["lock-empty"])
        var link = WidgetTextNode(text: "短标题")
        link.url = "scriptable:///run/Test?action=inc"
        let single = RenderedWidget(children: [.stack(.init(children: [.text(link), .text(.init(text: "5"))]))])
        XCTAssertTrue(ScriptableLinter.lockScreenDiagnostics(widget: single, family: .accessoryInline).isEmpty)
        let result = AssistantTools.summary(family: .accessoryCircular, diagnostics: issues, result: nil,
                                            statuses: [], network: false, dialogs: false, interactions: true)
        XCTAssertTrue(result.contains("lock-density, lock-overflow, lock-no-action"))
        XCTAssertFalse(result.contains("private"))
    }

    func testLocalGuideOptionsAndActionsStayAligned() throws {
        let layout = AssistantCard.lockLayout
        XCTAssertEqual(layout.choices.count, layout.actions.count)
        XCTAssertEqual(layout.actions, [.circular, .rectangular, .inline])
        XCTAssertEqual(AssistantCard.previewSettings.choices, ["深色壁纸", "组件交互", "脚本表单"])
        XCTAssertTrue(AssistantCard.previewSettings.multiple)
        for card in [layout, AssistantCard.previewSettings, .direction] {
            XCTAssertEqual(try JSONDecoder().decode(AssistantCard.self, from: JSONEncoder().encode(card)), card)
        }
    }
}
