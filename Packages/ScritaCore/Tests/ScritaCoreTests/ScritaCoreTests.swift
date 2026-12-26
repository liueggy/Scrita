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

    func testSSEParser() {
        let chunk = #"data: {"choices":[{"delta":{"content":"const w = "}}]}"#
        let parsed = SSEParser.parseLine(chunk)
        XCTAssertEqual(parsed?.deltaContent, "const w = ")
        XCTAssertEqual(parsed?.isDone, false)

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

    func testWidgetTreeRoundTrip() throws {
        let widget = RenderedWidget(
            backgroundColor: WidgetColorValue(lightHex: "#FFFFFF", darkHex: "#000000"),
            children: [
                .text(WidgetTextNode(text: "Hello")),
                .spacer(WidgetSpacerNode(length: 8)),
                .stack(WidgetStackNode(children: [
                    .image(WidgetImageNode(canvasId: "canvas_1"))
                ]))
            ]
        )
        let data = try JSONEncoder().encode(widget)
        let decoded = try JSONDecoder().decode(RenderedWidget.self, from: data)
        XCTAssertEqual(decoded, widget)
    }

    func testStarterTemplatesAndSettings() {
        let templates = WidgetTemplates.starterProjects
        XCTAssertEqual(templates.count, 4)
        for tpl in templates {
            XCTAssertTrue(tpl.code.contains("Script.setWidget"))
            XCTAssertTrue(tpl.code.contains("Script.complete()"))
        }
        let settings = AppSettings()
        XCTAssertEqual(settings.accentPresetId, "coral")
        XCTAssertEqual(settings.resolvedAccentHex(isDark: true), "#FF7452")
    }
}
