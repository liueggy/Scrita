import XCTest
@testable import ScritaCore

final class AssistantFunctionTests: XCTestCase {
    private var toolbox: AssistantToolbox {
        AssistantToolbox(family: .accessoryInline, diagnostics: [],
                         result: RuntimeExecutionResult(errorMessage: "HIDDEN_TOKEN", errorLine: 5),
                         statuses: [401], network: false, dialogs: true, interactions: true)
    }

    func testOnlyTheReadCatalogAndFixedButtonsAreOffered() throws {
        let definitions = AssistantToolbox().definitions
        let json = String(decoding: try JSONSerialization.data(withJSONObject: definitions), as: UTF8.self)
        XCTAssertFalse(json.contains("preview-report"))
        XCTAssertTrue(json.contains("scrita_present"))
        XCTAssertTrue(json.contains("scrita_read"))
        XCTAssertTrue(json.contains("session-web"))
        for action in StudioAction.allCases { XCTAssertTrue(json.contains(action.id)) }
        let allowed = String(decoding: try JSONSerialization.data(withJSONObject: toolbox.definitions), as: UTF8.self)
        XCTAssertTrue(allowed.contains("preview-report"))
        XCTAssertFalse(allowed.contains("HIDDEN_TOKEN"))
        XCTAssertGreaterThan(toolbox.estimatedDefinitionTokens, 0)
    }

    func testValidationNeverDispatchesUnknownToolsOrPrivateResources() {
        var result = AIChatResult(content: "")
        for (name, arguments) in [
            ("scrita_read", #"{"resource":"preview-report"}"#),
            ("scrita_read", #"{"resource":"https://example.com"}"#),
            ("scrita_read", #"{"resource":"request","url":"secret"}"#),
            ("scrita_present", #"{"title":"执行","actions":["login"]}"#),
            ("scrita_present", #"{"title":"执行","actions":["preview"]"#),
            ("exec", #"{"code":"JS"}"#)
        ] {
            result.calls = [.init(id: "test", name: name, arguments: arguments)]
            XCTAssertThrowsError(try AssistantToolbox().resolve(result))
        }
        let read = AssistantFunctionCall(id: "same", name: "scrita_read", arguments: #"{"resource":"session-login"}"#)
        result.calls = [read, read]
        XCTAssertThrowsError(try toolbox.resolve(result))
        result.calls = [read, .init(id: "other", name: "scrita_present", arguments: #"{"title":"测试","actions":["inline"]}"#)]
        XCTAssertThrowsError(try toolbox.resolve(result))
    }

    func testInterleavedStreamDeltasAndCompletion() throws {
        var chat = ChatStreamAccumulator()
        let lines = [
            #"data: {"choices":[{"delta":{"tool_calls":[{"index":1,"id":"b","function":{"name":"scrita_read","arguments":"{\"resource\":"}},{"index":0,"id":"a","function":{"name":"scrita_","arguments":"{\"resource\":\"lock-"}}]}}]}"#,
            #"data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"name":"read","arguments":"screen\"}"}},{"index":1,"function":{"arguments":"\"request\"}"}}]},"finish_reason":"tool_calls"}]}"#,
            #"data: {"usage":{"prompt_tokens":23,"completion_tokens":22}}"#,
            "data: [DONE]"
        ]
        for line in lines { try chat.push(line) { _ in } }
        let result = try chat.finish { _ in }
        XCTAssertEqual(result.usage?.totalTokens, 45)
        XCTAssertEqual(result.calls.map(\.id), ["a", "b"])
        XCTAssertEqual(result.content, "")
        XCTAssertTrue(chat.sawDone)
        guard case let .read(exchange) = try toolbox.resolve(result) else { return XCTFail("Expected reads") }
        XCTAssertEqual(exchange.responses.map(\.label), ["锁屏布局", "Request"])
        XCTAssertEqual(exchange.messages.compactMap { $0["role"] as? String }, ["assistant", "tool", "tool"])
    }

    func testIncompleteOutputAndReasoningDoNotReplaceCode() throws {
        for finish in ["length", "content_filter"] {
            XCTAssertThrowsError(try OpenAICompatibleClient.validatedReply(
                content: "const w = new ListWidget(); Script.setWidget(w)", reasoning: "",
                seconds: nil, usage: nil, calls: [], finishReason: finish, completed: true
            ))
        }
        let thought = #"{"choices":[{"message":{"content":"","reasoning_content":"private code"},"finish_reason":"stop"}]}"#
        XCTAssertThrowsError(try OpenAICompatibleClient.decodeChatResult(Data(thought.utf8)) { _ in })
        var partial = ChatStreamAccumulator()
        try partial.push(#"data: {"choices":[{"delta":{"content":"脚本"}}]}"#) { _ in }
        XCTAssertThrowsError(try partial.finish { _ in })
        var tools = AssistantFunctionCall.Collector()
        XCTAssertThrowsError(try tools.append([.init(index: 4, id: nil, name: nil, arguments: nil)]))
        XCTAssertThrowsError(try tools.append([.init(index: 0, id: "a", name: nil, arguments: String(repeating: "a", count: 8193))]))
    }

    #if os(macOS) || os(Linux)
    func testRealHTTPToolRoundTripAndFallback() async throws {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Bridge/model.cjs")
        let runtime = Process()
        runtime.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        runtime.arguments = ["node", fixture.path]
        let stdout = Pipe()
        runtime.standardOutput = stdout
        try runtime.run()
        defer { if runtime.isRunning { runtime.terminate() }; runtime.waitUntilExit() }
        let port = String(decoding: stdout.fileHandleForReading.availableData, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let address = "http://127.0.0.1:\(try XCTUnwrap(Int(port)))/v1"
        func send(_ model: String, _ tools: AssistantToolbox?) async throws -> AIChatResult {
            try await OpenAICompatibleClient.sendChatResult(
                baseURL: address, apiKey: "fixture-only", model: model, systemPrompt: "test",
                messages: [ChatMessage(role: .user, text: "继续")], temperature: 0.1,
                stream: model != "present", toolbox: tools, onStream: { _ in }
            )
        }
        let read = try await send("read", toolbox)
        XCTAssertEqual(read.toolLabels, ["预览摘要", "登录与安全输入"])
        XCTAssertEqual(read.usage?.totalTokens, 76)
        XCTAssertEqual(AssistantReply(read.content).card?.choices, ["令牌", "网页"])
        let question = try await send("present", AssistantToolbox())
        XCTAssertEqual(question.toolLabels, ["交互选项"])
        XCTAssertEqual(AssistantReply(question.content).card?.actions, [.inline])
        let fallback = try await send("compat", AssistantToolbox())
        XCTAssertEqual(fallback.content, "兼容回复")
        let off = try await send("disabled", nil)
        XCTAssertEqual(off.content, "无需工具")
        for model in ["private", "bad", "repeat"] {
            do {
                _ = try await send(model, AssistantToolbox())
                XCTFail("Unauthorized or repeated call completed")
            } catch OpenAIClientError.decodingError { }
        }
    }
    #endif
}
