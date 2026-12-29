import XCTest
@testable import ScritaCore

final class KnowledgeAndCompatTests: XCTestCase {
    func testKnowledgeRetrieverRanksAndBudgets() {
        let skill = KnowledgeItem(title: "Nothing 规范", content: "纯黑底色与单个强调红。", kind: .skill, isEnabled: true)
        let weatherDoc = KnowledgeItem(
            title: "天气接口说明",
            content: "调用 weather api 获取 temperature 与 condition 字段，失败回退本地缓存。",
            kind: .document,
            isEnabled: true,
            tags: ["weather", "天气", "api"]
        )
        let stockDoc = KnowledgeItem(
            title: "股票行情说明",
            content: "使用 finance endpoint 获取 ticker 涨跌幅与收盘价。",
            kind: .document,
            isEnabled: true,
            tags: ["stock", "股票"]
        )
        let disabledDoc = KnowledgeItem(
            title: "禁用天气文档",
            content: "weather temperature condition",
            kind: .document,
            isEnabled: false
        )

        let picked = KnowledgeRetriever.retrieve(
            query: "帮我做一个天气组件，展示 weather 温度",
            items: [skill, stockDoc, weatherDoc, disabledDoc],
            maxItems: 2,
            maxTotalChars: 1000
        )
        XCTAssertEqual(picked.map(\.title), ["Nothing 规范", "天气接口说明"])
    }

    func testAssistantReplyExtractsMermaidAndHTMLEmbedsAndWidgetPreview() {
        let raw = """
        这是组件架构说明：
        ```mermaid
        flowchart LR
          A[API 请求] --> B[离线缓存]
          B --> C[ListWidget 渲染]
        ```
        ```html
        <div><strong>预览</strong></div>
        ```
        """
        let reply = AssistantReply(raw)
        XCTAssertEqual(reply.embeds.count, 2)
        XCTAssertEqual(reply.embeds[0].kind, .mermaid)
        XCTAssertEqual(reply.embeds[1].kind, .html)
        XCTAssertFalse(reply.body.contains("flowchart"))
        XCTAssertFalse(reply.body.contains("<div>"))
        XCTAssertEqual(reply.displayText(applied: false), "这是组件架构说明：")

        let scriptReply = AssistantReply("""
        ```javascript
        const w = new ListWidget();
        w.addText("Hi");
        await Widget.preview(w);
        ```
        """)
        let applied = scriptReply.applying(to: "")
        XCTAssertNotNil(applied)
        XCTAssertEqual(applied?.mode, "full")
    }

    func testAppSettingsLegacyDecodeProvidesBuiltInSkills() throws {
        let legacyJSON = #"{"accentPresetId":"nothing-red","temperature":0.4}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.knowledgeItems.count, KnowledgeItem.builtInSkills.count)
    }

    func testBridgeSupportsExtendedAISyntaxAndWidgetPreview() throws {
        let harness = """
        const shim = \(String(reflecting: ScriptableBridgeJS.source));
        const vm = require("node:vm");
        const sandbox = {
          console,
          __scritaLog: () => {},
          __scritaIsDark: true,
          __scritaScriptName: "Compat",
          __scritaDevice: {},
          __scritaInitialKV: {},
          __scritaInitialFiles: {},
          config: { runsInApp: false, runsInWidget: true, widgetFamily: "medium" },
          args: { widgetParameter: "", queryParameters: {}, widgetAction: null }
        };
        sandbox.global = sandbox;
        sandbox.globalThis = sandbox;
        vm.createContext(sandbox);
        vm.runInContext(shim, sandbox);
        vm.runInContext(`
          (async () => {
            const w = new ListWidget();
            w.backgroundColor = Color.dynamic("#FFFFFF", "#0B0B0A");
            const s = w.addStack();
            const t = s.addText("AI OK");
            t.font = Font.lightMonospacedSystemFont(14);
            t.textColor = Color.pink();
            const sub = s.addText("Title");
            sub.font = Font.title();
            sub.textColor = Color.teal();
            const ctx = new DrawContext();
            ctx.size = new Size(40, 40);
            ctx.respectScreenScale = true;
            ctx.setLineCap("round");
            ctx.setLineJoin("round");
            ctx.setOpacity(0.8);
            ctx.setLineDash([2, 2], 0);
            ctx.setFillColor(Color.indigo());
            ctx.fillRect(new Rect(0, 0, 20, 20));
            const img = ctx.getImage();
            w.addImage(img);
            const fm = FileManager.local();
            const p1 = fm.joinPath(fm.documentsDirectory(), "a.txt");
            const p2 = fm.joinPath(fm.documentsDirectory(), "b.txt");
            fm.writeString(p1, "hello");
            fm.copy(p1, p2);
            if (fm.read(p2).toRawString() !== "hello") throw new Error("fm.copy/read failed");
            fm.move(p2, p1 + ".bak");
            if (!fm.fileExists(p1 + ".bak")) throw new Error("fm.move failed");
            Script.setShortcutOutput("ok");
            if (Script.shortcutOutput !== "ok") throw new Error("shortcutOutput failed");
            await Widget.preview(w);
            await Widget.reloadUserWidgets();
            await Widget.reloadTestWidgets();
            const d = Data.fromString("abc");
            if (!Image.fromData(d)) throw new Error("Image.fromData failed");
            Script.complete();
            Script.exit();
            const res = JSON.parse(__scritaCollectResult());
            if (!res.widget || !res.completed) throw new Error("Missing widget output");
          })().catch(e => { console.error(e); process.exit(1); });
        `, sandbox);
        """
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        proc.arguments = ["node", "-e", harness]
        let errPipe = Pipe()
        proc.standardError = errPipe
        try proc.run()
        proc.waitUntilExit()
        if proc.terminationStatus != 0 {
            let errText = String(decoding: errPipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            XCTFail("JS compatibility harness failed: \(errText)")
        }
    }
}
