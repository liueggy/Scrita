import XCTest

final class VoiceInputUITests: XCTestCase {
    @MainActor
    private func openChat(_ app: XCUIApplication, enabled: Bool = true) throws -> XCUIElement {
        app.launchArguments += ["-voice.holdEnabled", enabled ? "YES" : "NO"]
        app.launch()
        let project = app.buttons["服务器监控"].firstMatch
        XCTAssertTrue(project.waitForExistence(timeout: 15))
        project.tap()
        let input = app.descendants(matching: .any)["assistant.composer"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        XCTAssertTrue(input.isHittable)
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
        let field = try openChat(app)
        let origin = field.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5))
        origin.press(forDuration: 0.7, thenDragTo: origin.withOffset(CGVector(dx: 0, dy: -114)))
        XCTAssertFalse(app.buttons["voice.done"].exists)
        XCTAssertFalse(app.buttons["发送"].isEnabled)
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
}
