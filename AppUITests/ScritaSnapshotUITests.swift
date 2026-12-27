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

        // Open Settings hub tab
        let settingsTab = app.tabBars.buttons["设置"].firstMatch
        if settingsTab.waitForExistence(timeout: 5) {
            settingsTab.tap()
            sleep(1)
            saveScreenshot(name: "05_Settings")

            // Open AI Providers sub-page
            let providersRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'AI 服务商'")).firstMatch
            if providersRow.waitForExistence(timeout: 5) {
                providersRow.tap()
                sleep(1)
                saveScreenshot(name: "06_Providers")

                // Open first provider detail (DeepSeek) to verify empty placeholder models & centered fetch button
                let firstProvider = app.buttons.matching(NSPredicate(format: "label CONTAINS 'DeepSeek'")).firstMatch
                if firstProvider.waitForExistence(timeout: 5) {
                    firstProvider.tap()
                    sleep(1)
                    saveScreenshot(name: "07_ProviderDetail")
                    let back1 = app.navigationBars.buttons.element(boundBy: 0).firstMatch
                    if back1.exists { back1.tap() }
                }

                let back2 = app.navigationBars.buttons.element(boundBy: 0).firstMatch
                if back2.exists { back2.tap() }
                sleep(1)
            }

            // Open Logs sub-page
            let logsRow = app.buttons.matching(NSPredicate(format: "label CONTAINS '运行与网络日志'")).firstMatch
            if logsRow.waitForExistence(timeout: 5) {
                logsRow.tap()
                sleep(1)
                saveScreenshot(name: "08_Logs")
            }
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
