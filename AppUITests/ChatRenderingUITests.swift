import XCTest

final class ChatRenderingUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor private func open(_ message: String, streaming: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["SCRITA_UI_MARKDOWN"] = message
        app.launchEnvironment["SCRITA_UI_REASONING"] = "**先比较尺寸**，再选择信息层级。"
        if streaming {
            app.launchArguments += ["-testChatStream", "-testVoiceGesture", "-watchComposerKeyboard", "-voice.holdEnabled", "YES"]
        }
        app.launch()
        let project = app.buttons["服务器监控"].firstMatch
        XCTAssertTrue(project.waitForExistence(timeout: 15))
        project.tap()
        return app
    }

    @MainActor private func check(_ label: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let matching = app.staticTexts.matching(NSPredicate(format: "label == %@", label)).firstMatch
        XCTAssertTrue(matching.waitForExistence(timeout: 10), label, file: file, line: line)
    }

    @MainActor private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor func testSavedReplyRendersBlocksAndReasoning() {
        let app = open("""
        ## 三种锁屏布局

        > **建议：**让最重要的数值一眼可见。

        | 形状 | 适合展示 | 信息量 |
        | :--- | :--- | ---: |
        | 圆形 | **进度** | 1 项 |
        | 矩形 | 标题与趋势 | 3 项 |

        - [x] 检查浅色壁纸
        - [ ] 调整 `padding`
        """)
        check("三种锁屏布局", in: app)
        check("锁屏组件怎么排版？", in: app)
        check("先比较尺寸，再选择信息层级。", in: app)
        check("建议：让最重要的数值一眼可见。", in: app)
        check("进度", in: app)
        check("调整 padding", in: app)
        XCTAssertFalse(app.staticTexts["## 三种锁屏布局"].exists)
        capture("36_ChatMarkdown")
    }

    @MainActor func testStreamingCodeIsVerbatimAndFencesStayOutOfTheReply() {
        let app = open("""
        ### 先放标题
        1. 加入 **实时延迟**
        2. 将 `CPU` 放在第二行

        ```example
        const title = "**保持原样**";
        ```

        再适配 **深色模式**
        """, streaming: true)
        check("再适配 深色模式", in: app)
        check("先放标题", in: app)
        check("加入 实时延迟", in: app)
        check("const title = \"**保持原样**\";", in: app)
        check("先比较尺寸，再选择信息层级。", in: app)
        let copy = app.buttons["chat.copyCode"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        XCTAssertTrue(copy.isHittable)
        capture("37_StreamingMarkdown")
        copy.tap()
        let copied = expectation(for: NSPredicate(format: "label == %@", "代码已复制"), evaluatedWith: copy)
        wait(for: [copied], timeout: 3)
        let field = app.descendants(matching: .any)["assistant.composer"].firstMatch
        field.press(forDuration: 0.7)
        XCTAssertEqual(field.value as? String, "测试语音草稿")
        XCTAssertFalse(app.staticTexts["test.keyboardShown"].exists)
        XCTAssertTrue(app.buttons["暂停生成"].isEnabled)
    }

    @MainActor func testOptionsAreFormattedAndRemainSelectable() {
        let app = open("""
        可以先选择 **信息密度**，再微调字体。

        ```scrita-ui
        {"title":"**选择布局**","choices":["**圆形**","矩形 · `CPU`","行内"]}
        ```
        """)
        check("选择布局", in: app)
        let choice = app.buttons["assistant.choice.**圆形**"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 6))
        XCTAssertTrue(choice.label.contains("圆形"))
        XCTAssertFalse(choice.label.contains("**"))
        let use = app.buttons["assistant.useSelection"].firstMatch
        XCTAssertFalse(use.isEnabled)
        choice.tap()
        XCTAssertTrue(use.isEnabled)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        capture("41_ChatOptions")
    }
}
