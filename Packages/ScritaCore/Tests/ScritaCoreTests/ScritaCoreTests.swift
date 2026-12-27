import XCTest
@testable import ScritaCore

final class ScritaCoreTests: XCTestCase {
    func testURLNormalizationAndEndpoints() throws {
        XCTAssertEqual(
            try OpenAICompatibleClient.modelsURL(baseURL: "https://api.example.com").absoluteString,
            "https://api.example.com/v1/models"
        )
        XCTAssertEqual(
            try OpenAICompatibleClient.modelsURL(baseURL: "https://openrouter.ai/api/v1/").absoluteString,
            "https://openrouter.ai/api/v1/models"
        )
        XCTAssertEqual(
            try OpenAICompatibleClient.chatCompletionsURL(baseURL: "relay.example.com/v1/chat/completions").absoluteString,
            "https://relay.example.com/v1/chat/completions"
        )
        XCTAssertEqual(
            try OpenAICompatibleClient.chatCompletionsURL(baseURL: "https://api.deepseek.com/v1\n\u{200B}").absoluteString,
            "https://api.deepseek.com/v1/chat/completions"
        )
    }

    func testAIKeySanitizer() {
        XCTAssertEqual(AIKeySanitizer.cleanKey("  sk-1234567890\n\r "), "sk-1234567890")
        XCTAssertEqual(AIKeySanitizer.cleanKey("Bearer sk-abcdef\u{200B}1234"), "sk-abcdef1234")
        XCTAssertEqual(AIKeySanitizer.cleanKey("bearer SK-xyz"), "SK-xyz")
        XCTAssertEqual(AIKeySanitizer.maskKey(""), "未设置")
        XCTAssertEqual(AIKeySanitizer.maskKey("12345"), "••••")
        XCTAssertEqual(AIKeySanitizer.maskKey("sk-1234567890\n"), "sk-1••••7890")
    }

    func testDefaultsHaveNoPlaceholderModels() {
        let defaults = AIProvider.defaults
        XCTAssertEqual(defaults.count, 3)
        for p in defaults {
            XCTAssertTrue(p.models.isEmpty, "\(p.name) should not ship hardcoded placeholder models")
        }
        let legacy = AIProvider(
            name: "OpenRouter",
            baseURL: "https://openrouter.ai/api/v1",
            models: [
                AIModelItem(id: "openai/gpt-5"),
                AIModelItem(id: "anthropic/claude-sonnet-4.5"),
                AIModelItem(id: "google/gemini-2.5-pro"),
                AIModelItem(id: "openai/gpt-4.1-mini")
            ]
        )
        XCTAssertTrue(legacy.hasOnlyLegacyPlaceholders)
    }

    func testDecodeModelsRelaxedFormats() throws {
        let openAIData = #"{"data":[{"id":"openai/gpt-5"},{"id":"deepseek-chat"},{"id":"openai/gpt-5"}]}"#.data(using: .utf8)!
        let decoded = try OpenAICompatibleClient.decodeModels(from: openAIData)
        XCTAssertEqual(decoded.count, 2)
        XCTAssertTrue(decoded.first(where: { $0.id == "openai/gpt-5" })?.supportsVision == true)
        XCTAssertTrue(decoded.first(where: { $0.id == "deepseek-chat" })?.supportsVision == false)

        let arrayData = #"["claude-4.5-sonnet","qwen-3-coder"]"#.data(using: .utf8)!
        let arrDecoded = try OpenAICompatibleClient.decodeModels(from: arrayData)
        XCTAssertEqual(arrDecoded.count, 2)
    }

    func testBuildChatBodySanitizesAlternationAndReasonerTemperature() throws {
        let msgs = [
            ChatMessage(role: .user, text: "First"),
            ChatMessage(role: .assistant, text: "请求失败：timeout"),
            ChatMessage(role: .user, text: "Second"),
            ChatMessage(role: .assistant, text: "…"),
            ChatMessage(role: .assistant, text: "Done")
        ]
        let data = try OpenAICompatibleClient.buildChatBody(
            model: "deepseek-reasoner",
            systemPrompt: "sys",
            messages: msgs,
            temperature: 0.7,
            stream: true
        )
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(json["temperature"], "deepseek-reasoner should omit temperature")
        let payloadMsgs = try XCTUnwrap(json["messages"] as? [[String: Any]])
        XCTAssertEqual(payloadMsgs.count, 3) // system, merged user, assistant
        XCTAssertEqual(payloadMsgs[1]["role"] as? String, "user")
        XCTAssertEqual(payloadMsgs[1]["content"] as? String, "First\n\nSecond")
        XCTAssertEqual(payloadMsgs[2]["role"] as? String, "assistant")
        XCTAssertEqual(payloadMsgs[2]["content"] as? String, "Done")
    }

    func testSSEParserContentReasoningAndError() {
        let chunk = #"data: {"choices":[{"delta":{"content":"const w = "}}]}"#
        let parsed = SSEParser.parseLine(chunk)
        XCTAssertEqual(parsed?.deltaContent, "const w = ")
        XCTAssertNil(parsed?.reasoningDelta)
        XCTAssertEqual(parsed?.isDone, false)

        let reasoningChunk = #"data: {"choices":[{"delta":{"reasoning_content":"先分析布局"}}]}"#
        let reasoningParsed = SSEParser.parseLine(reasoningChunk)
        XCTAssertNil(reasoningParsed?.deltaContent)
        XCTAssertEqual(reasoningParsed?.reasoningDelta, "先分析布局")
        XCTAssertEqual(reasoningParsed?.isDone, false)

        let errChunk = #"data: {"error":{"message":"rate limit exceeded"}}"#
        let errParsed = SSEParser.parseLine(errChunk)
        XCTAssertEqual(errParsed?.errorMessage, "rate limit exceeded")
        XCTAssertEqual(errParsed?.isDone, true)

        let done = SSEParser.parseLine("data: [DONE]")
        XCTAssertEqual(done?.isDone, true)
        XCTAssertNil(SSEParser.parseLine(": keep-alive"))
    }

    func testScriptableURLBuilder() {
        XCTAssertEqual(ScriptableURLBuilder.buildURL(mode: .add, scriptName: "Test")?.absoluteString, "scriptable:///add")
        XCTAssertEqual(
            ScriptableURLBuilder.buildURL(mode: .open, scriptName: "服务器监控")?.absoluteString,
            "scriptable:///open/%E6%9C%8D%E5%8A%A1%E5%99%A8%E7%9B%91%E6%8E%A7"
        )
        XCTAssertEqual(
            ScriptableURLBuilder.buildURL(mode: .run, scriptName: "My Widget", openEditor: true)?.absoluteString,
            "scriptable:///run/My%20Widget?openEditor=true"
        )
        XCTAssertEqual(ScriptableURLBuilder.sanitizedFilename(from: "服务器/监控", mode: .original), "服务器-监控.js")
        XCTAssertTrue(ScriptableURLBuilder.sanitizedFilename(from: "My Widget!", mode: .slug).hasSuffix(".js"))
    }

    func testCodeExtractorAndDiff() {
        let reply = """
        已完成修改：
        ```javascript
        const w = new ListWidget();
        w.addText("Hi");
        Script.setWidget(w);
        Script.complete();
        ```
        """
        let extracted = ScriptableCodeExtractor.extractJavaScript(from: reply)
        XCTAssertNotNil(extracted)
        XCTAssertTrue(extracted?.contains("Script.setWidget") == true)
        XCTAssertEqual(ScriptableCodeExtractor.diffSummary(oldCode: "a\nb", newCode: "a\nc\nd"), "+2 / -1")
    }

    func testWidgetTreeRoundTripAndAppLogFormatter() throws {
        let widget = RenderedWidget(
            backgroundColor: WidgetColorValue(lightHex: "#FFFFFF", darkHex: "#000000"),
            children: [
                .text(WidgetTextNode(text: "Hello")),
                .spacer(WidgetSpacerNode(length: 8)),
                .stack(WidgetStackNode(url: "scriptable:///run/Test?action=inc", children: [
                    .image(WidgetImageNode(canvasId: "canvas_1"))
                ]))
            ]
        )
        let data = try JSONEncoder().encode(widget)
        let decoded = try JSONDecoder().decode(RenderedWidget.self, from: data)
        XCTAssertEqual(decoded, widget)

        let report = AppLogFormatter.formatExportText(
            entries: [AppLogEntry(category: .ai, level: .error, title: "请求失败", detail: "HTTP 401\nBad key")],
            appVersion: "1.1.0",
            systemInfo: "iOS 26.5",
            activeModelInfo: "DeepSeek · deepseek-chat"
        )
        XCTAssertTrue(report.contains("Scrita 诊断日志"))
        XCTAssertTrue(report.contains("HTTP 401"))
    }

    func testFlatTemplatesAndSettings() {
        let templates = WidgetTemplates.allTemplates
        XCTAssertEqual(templates.count, 9)
        XCTAssertEqual(WidgetTemplates.starterProjects.count, 4)
        for tpl in templates {
            XCTAssertFalse(tpl.code.contains("LinearGradient"), "\(tpl.name) should be flat with no LinearGradient")
            XCTAssertTrue(tpl.code.contains("config.runsInWidget"), "\(tpl.name) should check config.runsInWidget")
            XCTAssertTrue(tpl.code.contains("presentMedium"), "\(tpl.name) should support in-app preview")
            XCTAssertTrue(tpl.code.contains("Alert"), "\(tpl.name) should include interactive Alert menu")
            XCTAssertTrue(tpl.code.contains("Script.setWidget"), "\(tpl.name) should call Script.setWidget")
            XCTAssertTrue(tpl.code.contains("Script.complete()"), "\(tpl.name) should call Script.complete()")
            XCTAssertTrue(tpl.code.contains("queryParameters"), "\(tpl.name) should handle interactive queryParameters")
            XCTAssertTrue(tpl.code.contains("refreshAfterDate"), "\(tpl.name) should configure refreshAfterDate")
        }
        let settings = AppSettings()
        XCTAssertEqual(settings.accentPresetId, "nothing-red")
        XCTAssertEqual(settings.tokenSaverMode, true)
        XCTAssertEqual(settings.jumpMode, .add)
        XCTAssertEqual(settings.reasoningEffort, .auto)
        XCTAssertEqual(settings.autoExpandReasoning, false)
        XCTAssertEqual(settings.autoPreviewOnEdit, true)
        XCTAssertEqual(settings.enableHaptics, true)
        XCTAssertEqual(settings.resolvedAccentHex(isDark: true), "#FF3B30")
        XCTAssertFalse(settings.systemPromptExtra.contains("渐变背景"))
        // Legacy coral remains readable for existing users
        var legacy = AppSettings()
        legacy.accentPresetId = "coral"
        XCTAssertEqual(legacy.resolvedAccentHex(isDark: true), "#FF7452")
    }

    func testReasoningEffortPayloadMapping() throws {
        let msgs = [ChatMessage(role: .user, text: "Hi")]

        // DeepSeek API with .high -> thinking enabled + reasoning_effort high + no temperature
        let dsHighData = try OpenAICompatibleClient.buildChatBody(
            baseURL: "https://api.deepseek.com/v1",
            model: "deepseek-flash",
            systemPrompt: "sys",
            messages: msgs,
            temperature: 0.4,
            reasoningEffort: .high,
            stream: true
        )
        let dsHigh = try XCTUnwrap(JSONSerialization.jsonObject(with: dsHighData) as? [String: Any])
        XCTAssertEqual(dsHigh["reasoning_effort"] as? String, "high")
        XCTAssertEqual((dsHigh["thinking"] as? [String: Any])?["type"] as? String, "enabled")
        XCTAssertNil(dsHigh["temperature"])

        // DeepSeek API with .none -> thinking disabled + reasoning_effort none + keeps temperature
        let dsNoneData = try OpenAICompatibleClient.buildChatBody(
            baseURL: "https://api.deepseek.com/v1",
            model: "deepseek-flash",
            systemPrompt: "sys",
            messages: msgs,
            temperature: 0.4,
            reasoningEffort: .none,
            stream: true
        )
        let dsNone = try XCTUnwrap(JSONSerialization.jsonObject(with: dsNoneData) as? [String: Any])
        XCTAssertEqual(dsNone["reasoning_effort"] as? String, "none")
        XCTAssertEqual((dsNone["thinking"] as? [String: Any])?["type"] as? String, "disabled")
        XCTAssertEqual(dsNone["temperature"] as? Double, 0.4)

        // OpenRouter with .none -> reasoning: { enabled: false }
        let orNoneData = try OpenAICompatibleClient.buildChatBody(
            baseURL: "https://openrouter.ai/api/v1",
            model: "deepseek/deepseek-r1",
            systemPrompt: "sys",
            messages: msgs,
            temperature: 0.4,
            reasoningEffort: .none,
            stream: true
        )
        let orNone = try XCTUnwrap(JSONSerialization.jsonObject(with: orNoneData) as? [String: Any])
        XCTAssertEqual((orNone["reasoning"] as? [String: Any])?["enabled"] as? Bool, false)
        XCTAssertNil(orNone["reasoning_effort"])

        // OpenAI / generic with .max -> clamped to "high"
        let oaiMaxData = try OpenAICompatibleClient.buildChatBody(
            baseURL: "https://api.openai.com/v1",
            model: "gpt-5",
            systemPrompt: "sys",
            messages: msgs,
            temperature: 0.4,
            reasoningEffort: .max,
            stream: true
        )
        let oaiMax = try XCTUnwrap(JSONSerialization.jsonObject(with: oaiMaxData) as? [String: Any])
        XCTAssertEqual(oaiMax["reasoning_effort"] as? String, "high")
        XCTAssertNil(oaiMax["temperature"])

        // Auto sends no reasoning fields
        let autoData = try OpenAICompatibleClient.buildChatBody(
            baseURL: "https://api.deepseek.com/v1",
            model: "deepseek-flash",
            systemPrompt: "sys",
            messages: msgs,
            temperature: 0.5,
            reasoningEffort: .auto,
            stream: true
        )
        let autoJson = try XCTUnwrap(JSONSerialization.jsonObject(with: autoData) as? [String: Any])
        XCTAssertNil(autoJson["reasoning_effort"])
        XCTAssertNil(autoJson["thinking"])
        XCTAssertEqual(autoJson["temperature"] as? Double, 0.5)
    }

    func testLegacyAppSettingsDecodingDefaultsNewFields() throws {
        let legacyJSON = #"{"accentPresetId":"indigo","temperature":0.8,"streamSSE":false}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(AppSettings.self, from: legacyJSON)
        XCTAssertEqual(decoded.accentPresetId, "indigo")
        XCTAssertEqual(decoded.temperature, 0.8)
        XCTAssertEqual(decoded.streamSSE, false)
        XCTAssertEqual(decoded.tokenSaverMode, true)
        XCTAssertEqual(decoded.reasoningEffort, .auto)
        XCTAssertEqual(decoded.autoExpandReasoning, false)
        XCTAssertEqual(decoded.autoPreviewOnEdit, true)
        XCTAssertEqual(decoded.enableHaptics, true)
    }

    func testSummarizeStreamingContent() {
        let proseOnly = OpenAICompatibleClient.summarizeStreamingContent("正在准备组件代码。")
        XCTAssertEqual(proseOnly.proseText, "正在准备组件代码。")
        XCTAssertNil(proseOnly.codeLineCount)

        let partial = OpenAICompatibleClient.summarizeStreamingContent("给你做一个点阵时钟：\n```javascript\nconst w = new ListWidget();\nw.addText('hi');")
        XCTAssertEqual(partial.proseText, "给你做一个点阵时钟：")
        XCTAssertEqual(partial.codeLineCount, 2)
        XCTAssertFalse(partial.isCodeFenceClosed)

        let closed = OpenAICompatibleClient.summarizeStreamingContent("已完成：\n```javascript\nconst a = 1;\nconst b = 2;\nconst c = 3;\n```\n已适配深浅色。")
        XCTAssertTrue(closed.proseText.contains("已完成："))
        XCTAssertTrue(closed.proseText.contains("已适配深浅色。"))
        XCTAssertEqual(closed.codeLineCount, 4)
        XCTAssertTrue(closed.isCodeFenceClosed)
    }

    func testScriptableLinterAndAutoWrapper() {
        let badCode = """
        const el = document.getElementById("x");
        const w = new ListWidget();
        const ctx = new DrawContext();
        ctx.size = new Size(900, 900);
        const data = await new Request("https://api.example.com").loadJSON();
        Script.setWidget(w);
        """
        let diags = ScriptableLinter.analyze(code: badCode)
        XCTAssertTrue(diags.contains(where: { $0.severity == .error && $0.line == 1 }))
        XCTAssertTrue(diags.contains(where: { $0.id == "no-inapp-preview" }))
        XCTAssertTrue(diags.contains(where: { $0.id == "drawctx-blurry" }))
        XCTAssertTrue(diags.contains(where: { $0.id.hasPrefix("drawctx-oversize") }))
        XCTAssertTrue(diags.contains(where: { $0.id == "complete-missing" }))
        XCTAssertTrue(diags.contains(where: { $0.id == "net-unwrapped" }))

        let fixed = ScriptableLinter.applyAllSafeFixes(code: "const ctx = new DrawContext();\nconst w = new ListWidget();\nScript.setWidget(w);")
        XCTAssertTrue(fixed.contains("config.runsInWidget"))
        XCTAssertTrue(fixed.contains("w.presentMedium()"))
        XCTAssertTrue(fixed.contains("ctx.respectScreenScale = true;"))
        XCTAssertTrue(fixed.contains("Script.complete()"))
    }

    func testCodeDiffEngine() {
        let diff = CodeDiffEngine.computeLineDiff(oldCode: "a\nb\nc", newCode: "a\nx\nc\nd")
        XCTAssertTrue(diff.contains(where: { $0.kind == .removed && $0.text == "b" }))
        XCTAssertTrue(diff.contains(where: { $0.kind == .added && $0.text == "x" }))
        XCTAssertTrue(diff.contains(where: { $0.kind == .added && $0.text == "d" }))
        XCTAssertTrue(diff.contains(where: { $0.kind == .unchanged && $0.text == "a" }))
    }

    func testTokenSaverPromptCompressionAndPatchApplier() throws {
        let raw = WidgetTemplates.serverMonitorCode
        let (compressed, kitBlock) = ScriptableCodeExtractor.compressKit(in: raw)
        XCTAssertNotNil(kitBlock)
        XCTAssertTrue(compressed.contains("// [SCRITA_KIT]"))
        XCTAssertLessThan(compressed.count, raw.count / 2)

        // Surgical patch hunk
        let patchReply = """
        已修改节点名。
        ```patch
        <<<
        tokyo: { n: "TOKYO", cpu: 42, mem: 68, ping: 18 },
        ===
        tokyo: { n: "TYO", cpu: 42, mem: 68, ping: 12 },
        >>>
        ```
        """
        let patched = try XCTUnwrap(ScriptableCodeExtractor.applyAIResponse(patchReply, to: raw))
        XCTAssertEqual(patched.mode, "patch")
        XCTAssertTrue(patched.code.contains("TYO"))
        XCTAssertTrue(patched.code.contains("Scrita kit"))

        // Rehydrate kit marker preserving custom theme block
        let darkThemed = WidgetTemplates.replaceThemeBlock(in: raw, with: ThemePreset.all[1])
        let rewriteReply = """
        ```javascript
        // [SCRITA_KIT]
        const w = newWidget();
        header(w, "NEW", "OK", null);
        await show(w);
        ```
        """
        let hydrated = try XCTUnwrap(ScriptableCodeExtractor.applyAIResponse(rewriteReply, to: darkThemed))
        XCTAssertEqual(hydrated.mode, "full")
        XCTAssertTrue(hydrated.code.contains("#000000"), "Should preserve custom Nothing Dark theme from current code")
        XCTAssertTrue(hydrated.code.contains("header(w, \"NEW\""))

        // Smart reference hints routing
        let calHint = ScriptablePromptBuilder.smartReferenceHints(for: "展示今日日程和提醒")
        XCTAssertTrue(calHint.contains("CalendarEvent.today()"))
        let btnHint = ScriptablePromptBuilder.smartReferenceHints(for: "加一个原生按钮打卡")
        XCTAssertTrue(btnHint.contains("addButton"))

        // History trimming + drop old images
        let msgs = [
            ChatMessage(role: .user, text: "m1", imageDataBase64: "OLD_IMG"),
            ChatMessage(role: .assistant, text: "a1"),
            ChatMessage(role: .user, text: "m2"),
            ChatMessage(role: .assistant, text: "a2"),
            ChatMessage(role: .user, text: "m3"),
            ChatMessage(role: .assistant, text: "a3"),
            ChatMessage(role: .user, text: "m4", imageDataBase64: "NEW_IMG")
        ]
        let bodyData = try OpenAICompatibleClient.buildChatBody(
            model: "gpt-5",
            systemPrompt: "sys",
            messages: msgs,
            temperature: 0.4,
            stream: true,
            maxHistoryMessages: 4
        )
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        let payloadMsgs = try XCTUnwrap(json["messages"] as? [[String: Any]])
        XCTAssertEqual(payloadMsgs.count, 5) // system + 4 latest
        let encodedStr = String(data: bodyData, encoding: .utf8) ?? ""
        XCTAssertFalse(encodedStr.contains("OLD_IMG"))
        XCTAssertTrue(encodedStr.contains("NEW_IMG"))

        // SSE opportunistic usage parsing
        let usageEvt = SSEParser.parseLine(#"data: {"choices":[],"usage":{"prompt_tokens":120,"completion_tokens":45}}"#)
        XCTAssertEqual(usageEvt?.usage?.promptTokens, 120)
        XCTAssertEqual(usageEvt?.usage?.completionTokens, 45)
    }

    func testNativeInteractiveWidgetTreeAndOpenSourceCatalog() throws {
        let widget = RenderedWidget(
            backgroundColor: WidgetColorValue(lightHex: "#F4F1EA", darkHex: "#0B0B0B"),
            refreshAfterTimestampMs: 1_800_000_000_000,
            children: [
                .progress(WidgetProgressNode(value: 72, style: "linear")),
                .control(WidgetControlNode(kind: "button", title: "+1", actionId: "inc")),
                .control(WidgetControlNode(kind: "toggle", title: "静音", actionId: "mute", isOn: true)),
                .stack(WidgetStackNode(actionId: "next", actionTitle: "切换", children: [
                    .text(WidgetTextNode(text: "OK"))
                ]))
            ]
        )
        let data = try JSONEncoder().encode(widget)
        let decoded = try JSONDecoder().decode(RenderedWidget.self, from: data)
        XCTAssertEqual(decoded, widget)
        XCTAssertEqual(decoded.nodeCount, 5)

        let schema = RequestCodeGenerator.compactSchemaSummary(from: #"{"rate":20.8,"items":[{"id":1,"name":"Tokyo"}],"ok":true}"#)
        XCTAssertTrue(schema.contains("rate: Number"))
        XCTAssertTrue(schema.contains("ok: Bool"))
        XCTAssertTrue(schema.contains("name: String"))

        let swapped = WidgetTemplates.replaceThemeBlock(in: WidgetTemplates.serverMonitorCode, with: ThemePreset.all[1])
        XCTAssertTrue(swapped.contains("#000000"))
        let restored = WidgetTemplates.replaceThemeBlock(in: swapped, with: ThemePreset.system)
        XCTAssertTrue(restored.contains("Color.dynamic"))
    }

    func testToolkitModelsAndProviderPresets() throws {
        XCTAssertEqual(ThemePreset.all.count, 8)
        XCTAssertGreaterThanOrEqual(SFSymbolCatalog.allSymbols.count, 100)
        XCTAssertGreaterThanOrEqual(VectorIconCatalog.all.count, 20)
        XCTAssertGreaterThanOrEqual(OpenSourceReference.all.count, 8)
        XCTAssertEqual(CodeSnippet.all.count, 11)
        XCTAssertGreaterThanOrEqual(ScriptableAPIDocItem.all.count, 10)
        XCTAssertEqual(AIProviderPreset.catalog.count, 10)

        let reqJS = RequestCodeGenerator.generateScriptableRequestJS(url: "https://api.example.com/v1", method: "POST", headers: ["X-Test": "1"])
        XCTAssertTrue(reqJS.contains("new Request"))
        XCTAssertTrue(reqJS.contains("POST"))
        XCTAssertTrue(reqJS.contains("try {"))

        let legacyProj = #"{"name":"旧组件","code":"const w = new ListWidget();"}"#.data(using: .utf8)!
        let decodedProj = try JSONDecoder().decode(WidgetProject.self, from: legacyProj)
        XCTAssertEqual(decodedProj.isPinned, false)
        XCTAssertNil(decodedProj.lastRenderMs)
        XCTAssertEqual(decodedProj.versions.count, 1)
    }
}
