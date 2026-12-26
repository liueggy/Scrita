import XCTest

final class ScritaSnapshotUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCaptureCoreScreens() throws {
        let app = XCUIApplication()
        app.launch()

        let widgetsTitle = app.navigationBars["组件"]
        XCTAssertTrue(widgetsTitle.waitForExistence(timeout: 15))
        saveScreenshot(name: "01_Widgets")

        // Open first widget project into Studio
        let firstCard = app.buttons.matching(NSPredicate(format: "label CONTAINS '服务器监控环'")).firstMatch
        if firstCard.waitForExistence(timeout: 5) {
            firstCard.tap()
            sleep(3)
            saveScreenshot(name: "02_Studio")

            // Open Model Picker sheet
            let modelBtn = app.buttons["选择模型"].firstMatch
            if modelBtn.waitForExistence(timeout: 5) {
                modelBtn.tap()
                sleep(1)
                saveScreenshot(name: "03_ModelPicker")
                let doneBtn = app.buttons["完成"].firstMatch
                if doneBtn.exists { doneBtn.tap() }
            }

            // Switch to Code tab (Runestone Tree-sitter JS editor)
            let codeTab = app.segmentedControls.buttons["代码"].firstMatch
            if codeTab.waitForExistence(timeout: 5) {
                codeTab.tap()
                sleep(1)
                saveScreenshot(name: "04_StudioCode")
            }

            // Return to root tab bar
            let backBtn = app.navigationBars.buttons.element(boundBy: 0).firstMatch
            if backBtn.exists { backBtn.tap() }
            sleep(1)
        }

        // Open Settings tab
        let settingsTab = app.tabBars.buttons["设置"].firstMatch
        if settingsTab.waitForExistence(timeout: 5) {
            settingsTab.tap()
            sleep(1)
            saveScreenshot(name: "05_Settings")
        }
    }

    @MainActor
    private func saveScreenshot(name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
