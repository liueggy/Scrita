import XCTest

/// Never starts a login, fetches a speech model or sends a model request.
final class SettingsFlowUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor private func settings() -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()
        let tab = app.tabBars.buttons["设置"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15))
        tab.tap()
        XCTAssertTrue(app.textFields["settings.search"].waitForExistence(timeout: 8))
        return app
    }

    @MainActor private func search(_ query: String, in app: XCUIApplication) {
        let field = app.textFields["settings.search"]
        field.tap()
        XCTAssertTrue(app.buttons["settings.search.cancel"].waitForExistence(timeout: 8))
        field.typeText(query)
    }

    @MainActor private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor private func flip(_ control: XCUIElement, to value: String) {
        XCTAssertTrue(control.isHittable)
        if control.frame.width > 100 {
            control.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
                .withOffset(CGVector(dx: -32, dy: 0)).tap()
        } else { control.tap() }
        let changed = expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: control)
        wait(for: [changed], timeout: 8)
    }

    @MainActor func testShortcutsAndRehearsalWithoutMicrophone() {
        let app = settings()
        for name in ["语音输入", "运行与联网", "AI 工具", "系统接口", "全部开关", "ChatGPT", "AI 服务商"] {
            let control = app.buttons["settings." + name].firstMatch
            XCTAssertTrue(control.waitForExistence(timeout: 6))
            XCTAssertTrue(control.isHittable, name)
        }
        search("tinyasr", in: app)
        XCTAssertFalse(app.buttons["settings.系统接口"].exists)
        let voice = app.buttons["settings.语音输入"].firstMatch
        XCTAssertTrue(voice.waitForExistence(timeout: 8))
        voice.tap()
        let practice = app.descendants(matching: .any)["voice.practice"].firstMatch
        XCTAssertTrue(practice.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["voice.download"].exists)
        practice.press(forDuration: 0.72)
        XCTAssertTrue(app.staticTexts["松手成功，文字会填入草稿"].waitForExistence(timeout: 7))
        let pt = practice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        pt.press(forDuration: 0.72, thenDragTo: pt.withOffset(CGVector(dx: 0, dy: -105)))
        XCTAssertTrue(app.staticTexts["取消成功，原草稿会保留"].waitForExistence(timeout: 7))
        XCTAssertTrue(app.buttons["voice.download"].isHittable)
        XCTAssertFalse(app.buttons["voice.stopDownload"].exists)
        capture("25_PracticeCancel")
    }

    @MainActor func testSwitchListAndInlineSearchUseTheSameValue() throws {
        let app = settings()
        let all = app.buttons["settings.全部开关"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 6))
        all.tap()
        let toggle = app.switches["voice.enabled"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 8))
        let initial = try XCTUnwrap(toggle.value as? String)
        let target = initial == "1" ? "0" : "1"
        capture("26_AllSwitches")
        flip(toggle, to: target)
        app.navigationBars["全部开关"].buttons.element(boundBy: 0).tap()
        let quick = app.buttons["settings.语音输入"].firstMatch
        XCTAssertTrue(quick.waitForExistence(timeout: 8))
        if target == "0" { XCTAssertEqual(quick.value as? String, "已关闭") }
        search("voice", in: app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 8))
        XCTAssertEqual(toggle.value as? String, target)
        capture("27_InlineSearch")
        flip(toggle, to: initial)
        app.buttons["settings.search.cancel"].tap()
        XCTAssertTrue(all.waitForExistence(timeout: 8))
    }

    @MainActor func testDraftAndProjectSurviveSetupAndBack() {
        let app = XCUIApplication()
        app.launch()
        let project = app.buttons["服务器监控"].firstMatch
        XCTAssertTrue(project.waitForExistence(timeout: 15))
        project.tap()
        let start = app.buttons["assistant.start.direction"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        let close = app.buttons["assistant.closeCard"]
        XCTAssertTrue(close.waitForExistence(timeout: 8))
        close.tap()
        XCTAssertTrue(app.buttons["studio.runSettings"].waitForExistence(timeout: 8))

        let preview = app.buttons["assistant.voiceSettings"]
        XCTAssertTrue(preview.isHittable)
        preview.tap()
        XCTAssertTrue(app.buttons["voice.done"].waitForExistence(timeout: 6))
        app.buttons["voice.done"].tap()
        let field = app.descendants(matching: .any)["assistant.composer"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        field.tap()
        field.typeText("475")
        let picker = app.buttons["assistant.models"].firstMatch
        guard picker.value as? String == "未选择" else {
            XCTFail("Expected an unconfigured simulator. Do not submit with a configured account.")
            return
        }
        app.buttons["发送"].tap()
        XCTAssertTrue(app.staticTexts["models.draftKept"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["models.chatgpt"].isHittable)
        let providers = app.buttons["models.providers"]
        XCTAssertTrue(providers.isHittable)
        capture("28_ConnectModel")
        providers.tap()
        let nav = app.navigationBars["AI 服务商"]
        XCTAssertTrue(nav.waitForExistence(timeout: 8))
        nav.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["models.done"].waitForExistence(timeout: 8))
        app.buttons["models.done"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        XCTAssertEqual(field.value as? String, "475")
        XCTAssertTrue(start.exists)
        XCTAssertFalse(app.buttons["暂停生成"].exists)
        capture("29_DraftKept")
    }
}
