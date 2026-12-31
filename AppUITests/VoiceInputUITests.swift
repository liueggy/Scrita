import XCTest

final class VoiceInputUITests: XCTestCase {
    @MainActor
    private func openChat(_ app: XCUIApplication, enabled: Bool = true, covered: Bool = false) throws -> XCUIElement {
        app.launchArguments += ["-voice.holdEnabled", enabled ? "YES" : "NO"]
        app.launch()
        let project = app.buttons["服务器监控"].firstMatch
        XCTAssertTrue(project.waitForExistence(timeout: 15))
        project.tap()
        let input = app.descendants(matching: .any)["assistant.composer"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        if !covered { XCTAssertTrue(input.isHittable) }
        return input
    }

    @MainActor
    func testDisabledHoldKeepsKeyboardEditing() throws {
        let app = XCUIApplication()
        app.launchArguments.append("-testVoiceGesture")
        let field = try openChat(app, enabled: false)
        field.tap()
        field.typeText("42")
        field.press(forDuration: 0.75)
        XCTAssertEqual(field.value as? String, "42")
        XCTAssertFalse(app.buttons["voice.done"].exists)
        XCTAssertFalse(app.buttons["暂停生成"].exists)
    }

    @MainActor
    func testFirstUseSwipeCancelsBeforeShowingSetup() throws {
        let app = XCUIApplication()
        app.launchArguments.append("-watchComposerKeyboard")
        let field = try openChat(app)
        let origin = field.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5))
        origin.press(forDuration: 0.7, thenDragTo: origin.withOffset(CGVector(dx: 0, dy: -114)))
        XCTAssertFalse(app.buttons["voice.done"].exists)
        XCTAssertFalse(app.buttons["发送"].isEnabled)
        XCTAssertFalse(app.staticTexts["test.keyboardShown"].exists)
        field.press(forDuration: 0.7)
        let done = app.buttons["voice.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["voice.download"].exists)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "21_VoiceSetup"
        shot.lifetime = .keepAlways
        add(shot)
        done.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["发送"].isEnabled)
        XCTAssertFalse(app.staticTexts["test.keyboardShown"].exists)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
    }

    @MainActor
    func testHoldAndReleaseOnlyFillDraftThenSwipePreservesText() throws {
        // Only the ASR result is injected. The gestures, field and send controls are real.
        let app = XCUIApplication()
        app.launchArguments.append("-testVoiceGesture")
        let field = try openChat(app)
        field.press(forDuration: 0.7)
        let filled = expectation(for: NSPredicate(format: "value == %@", "测试语音草稿"), evaluatedWith: field)
        wait(for: [filled], timeout: 7)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertTrue(app.buttons["发送"].isEnabled)
        XCTAssertFalse(app.buttons["暂停生成"].exists)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "22_VoiceDraft"
        shot.lifetime = .keepAlways
        add(shot)
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        field.typeText("12345")
        let before = try XCTUnwrap(field.value as? String)
        XCTAssertEqual(before, "测试语音草稿12345")
        let origin = field.coordinate(withNormalizedOffset: CGVector(dx: 0.74, dy: 0.5))
        origin.press(forDuration: 0.8, thenDragTo: origin.withOffset(CGVector(dx: 0, dy: -112)))
        XCTAssertEqual(field.value as? String, before)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertFalse(app.buttons["暂停生成"].exists)
        field.press(forDuration: 0.75)
        let appended = expectation(for: NSPredicate(format: "value == %@", before + "\n测试语音草稿"), evaluatedWith: field)
        wait(for: [appended], timeout: 7)
        XCTAssertFalse(app.menuItems.firstMatch.exists)
        XCTAssertFalse(app.buttons["暂停生成"].exists)
        let continued = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        continued.name = "35_VoiceContinued"
        continued.lifetime = .keepAlways
        add(continued)
    }

    @MainActor private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor func testHoldingAnIdleComposerNeverRequestsAKeyboard() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-testVoiceGesture", "-watchComposerKeyboard"]
        let field = try openChat(app)
        let opened = app.staticTexts["test.keyboardShown"]
        XCTAssertFalse(opened.exists)
        field.press(forDuration: 0.65)
        XCTAssertEqual(field.value as? String, "测试语音草稿")
        XCTAssertFalse(opened.exists)
        let start = field.coordinate(withNormalizedOffset: CGVector(dx: 0.33, dy: 0.5))
        start.press(forDuration: 0.68, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -124)))
        XCTAssertEqual(field.value as? String, "测试语音草稿")
        XCTAssertFalse(opened.exists)
        XCTAssertFalse(app.menuItems.firstMatch.exists)
        let wave = app.buttons["assistant.voiceMode"]
        XCTAssertTrue(wave.waitForExistence(timeout: 5))
        wave.tap()
        let keyboardButton = app.buttons["assistant.keyboard"]
        XCTAssertTrue(keyboardButton.waitForExistence(timeout: 5))
        field.tap()
        XCTAssertFalse(opened.exists)
        XCTAssertTrue(keyboardButton.exists)
        capture("38_HoldPad")
        field.press(forDuration: 0.7)
        XCTAssertEqual(field.value as? String, "测试语音草稿\n测试语音草稿")
        XCTAssertFalse(opened.exists)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        // Positive control: the same observer must fire for a deliberate tap.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.7)).tap()
        XCTAssertTrue(opened.waitForExistence(timeout: 6))
        field.typeText("82")
        XCTAssertEqual(field.value as? String, "测试语音草稿\n测试语音草稿82")
        wave.tap()
        XCTAssertTrue(keyboardButton.waitForExistence(timeout: 5))
        keyboardButton.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        XCTAssertEqual(field.value as? String, "测试语音草稿\n测试语音草稿82")
    }

    @MainActor func testRecordingAndCancellationFeedback() throws {
        for cancel in [false, true] {
            let app = XCUIApplication()
            app.launchArguments += ["-testVoiceGesture", "-testVoicePanel"]
            if cancel { app.launchArguments.append("-testCancelZone") }
            let field = try openChat(app, covered: true)
            let preview = app.staticTexts["voice.preview"].firstMatch
            XCTAssertTrue(preview.waitForExistence(timeout: 5))
            XCTAssertEqual(preview.label, cancel ? "原草稿会保留" : "把阅读目标改成每天九次，锁屏只显示剩余次数。")
            XCTAssertFalse(app.keyboards.firstMatch.exists)
            capture(cancel ? "40_VoiceCancel" : "39_VoiceRecording")
            app.buttons["取消听写"].firstMatch.tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["发送"].isEnabled)
            app.terminate()
        }
    }
}
