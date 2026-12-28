import XCTest
@testable import ScritaCore

#if os(macOS) || os(Linux)
final class PreviewBridgeTests: XCTestCase {
    func testTemplateRoundTripsAndInteractiveScenarios() throws {
        struct Result: Decodable {
            let widget: RenderedWidget
            let canvases: [String: DrawCanvasPayload]
            let files: [String: String]
            let kv: [String: String]
        }
        let templates = WidgetTemplates.allTemplates
        let recipe = try XCTUnwrap(RequestRecipe(address: "https://example.org/login?private=hidden#fragment",
                                                  method: "POST", header: "Authorization"))
        XCTAssertFalse(recipe.code.contains("hidden"))
        XCTAssertFalse(recipe.code.contains("fragment"))
        XCTAssertNil(RequestRecipe(address: "https://a:b@example.org", method: "GET", header: ""))
        let input: [String: Any] = [
            "recipe": recipe.code,
            "examples": SystemCapability.allCases.map { ["id": $0.id, "code": $0.example] },
            "starter": ThemePreset.makeStarterWidgetCode(name: "测试🤗\r\n新组件 · 很长很长的名称", preset: .system),
            "templates": templates.map { ["name": $0.name, "code": $0.code, "parameter": $0.widgetParameter] },
            "families": WidgetFamily.allCases.map(\.rawValue),
            "bridge": ScriptableBridgeJS.source
        ]
        let harness = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Bridge/preview.cjs")
        let runtime = Process()
        runtime.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        runtime.arguments = [ProcessInfo.processInfo.environment["SCRITA_JS_RUNNER"] ?? "node", harness.path]
        let stdin = Pipe(), stdout = Pipe()
        runtime.standardInput = stdin
        runtime.standardOutput = stdout
        try runtime.run()
        try stdin.fileHandleForWriting.write(contentsOf: JSONSerialization.data(withJSONObject: input))
        try stdin.fileHandleForWriting.close()
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        runtime.waitUntilExit()
        XCTAssertEqual(runtime.terminationStatus, 0)
        let results = try JSONDecoder().decode([Result].self, from: data)
        XCTAssertGreaterThan(results.count, templates.count * WidgetFamily.allCases.count * 2)
        XCTAssertTrue(results.allSatisfy { $0.widget.nodeCount > 0 })
        // The fixture emits a pair of app/widget results per family before its
        // targeted interaction cases. Check the actual decoded lock trees.
        let families = WidgetFamily.allCases
        for (index, result) in results.prefix(templates.count * families.count * 2).enumerated() {
            let family = families[(index / 2) % families.count]
            guard family.isLockScreen else { continue }
            let template = templates[index / (families.count * 2)]
            let findings = ScriptableLinter.lockScreenDiagnostics(widget: result.widget, family: family)
            XCTAssertTrue(findings.isEmpty, "\(template.name) · \(family.rawValue) · \(findings.map(\.id))")
        }
        guard case let .text(text) = results.last?.widget.children.first,
              case let .image(image) = results.last?.widget.children.last else { return XCTFail("Missing linked nodes") }
        XCTAssertEqual(text.url, "https://example.org")
        XCTAssertEqual(image.url, "scriptable:///run/?id=1")
    }
}
#endif
