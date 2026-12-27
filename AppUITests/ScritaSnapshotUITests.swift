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
        sleep(2) // Allow offline live thumbnail cache to render
        saveScreenshot(name: "01_Widgets")

        // Open first widget project into Studio
        let firstCard = app.buttons["服务器监控"].firstMatch
        let fallbackCard = app.buttons.matching(NSPredicate(format: "label CONTAINS '服务器监控'")).firstMatch
        let cardToTap = firstCard.exists ? firstCard : fallbackCard
        if cardToTap.waitForExistence(timeout: 5) {
            cardToTap.tap()
            sleep(3)
            saveScreenshot(name: "02_Studio")

            // Switch to Code tab (Runestone Tree-sitter JS editor + v2 toolbar)
            let codeTab = app.segmentedControls.buttons["代码"].firstMatch
            if codeTab.waitForExistence(timeout: 5) {
                codeTab.tap()
                sleep(1)
                saveScreenshot(name: "03_StudioCode")
            }

            // Switch to Inspector tab (Console / Sandbox / Preflight)
            let inspectorTab = app.segmentedControls.buttons["检查"].firstMatch
            if inspectorTab.waitForExistence(timeout: 5) {
                inspectorTab.tap()
                sleep(1)
                saveScreenshot(name: "04_StudioInspector")
            }

            // Return to root tab bar
            let backBtn = app.navigationBars.buttons.element(boundBy: 0).firstMatch
            if backBtn.exists { backBtn.tap() }
            sleep(1)
        }

        // Open Templates tab (9 live templates)
        let templatesTab = app.tabBars.buttons["模板"].firstMatch
        if templatesTab.waitForExistence(timeout: 5) {
            templatesTab.tap()
            sleep(2)
            saveScreenshot(name: "05_Templates")
        }

        // Open Toolkit tab (Gradient Studio / SF Symbols / API Tester / Docs)
        let toolkitTab = app.tabBars.buttons["工具"].firstMatch
        if toolkitTab.waitForExistence(timeout: 5) {
            toolkitTab.tap()
            sleep(1)
            saveScreenshot(name: "06_Toolkit")
        }

        // Open Settings hub tab
        let settingsTab = app.tabBars.buttons["设置"].firstMatch
        if settingsTab.waitForExistence(timeout: 5) {
            settingsTab.tap()
            sleep(1)
            saveScreenshot(name: "07_Settings")

            // Open AI Providers sub-page -> DeepSeek detail
            let providersRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'AI 服务商'")).firstMatch
            if providersRow.waitForExistence(timeout: 5) {
                providersRow.tap()
                sleep(1)
                let firstProvider = app.buttons.matching(NSPredicate(format: "label CONTAINS 'DeepSeek'")).firstMatch
                if firstProvider.waitForExistence(timeout: 5) {
                    firstProvider.tap()
                    sleep(1)
                    saveScreenshot(name: "08_ProviderDetail")
                }
            }
        }
    }

    @MainActor
    func testInteractiveRunAndStudioSettings() {
        let app = XCUIApplication()
        app.launch()
        let card = app.buttons["服务器监控"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.tap()
        let run = app.buttons["studio.run"]
        let ready = NSPredicate(format: "label == %@", "应用运行")
        XCTAssertTrue(run.waitForExistence(timeout: 10))
        let finished = expectation(for: ready, evaluatedWith: run)
        wait(for: [finished], timeout: 10)
        run.tap()
        let option = app.buttons["script.action.1"]
        XCTAssertTrue(option.waitForExistence(timeout: 8))
        saveScreenshot(name: "09_ScriptMenu")
        option.tap()
        let node = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "NODE / SGP")).firstMatch
        XCTAssertTrue(node.waitForExistence(timeout: 10))
        app.buttons["studio.focus"].tap()
        XCTAssertTrue(app.buttons["返回编辑"].waitForExistence(timeout: 5))
        saveScreenshot(name: "10_ExpandedPreview")
        app.buttons["studio.focus"].tap()
        app.buttons["studio.runSettings"].tap()
        XCTAssertTrue(app.switches["studio.network"].waitForExistence(timeout: 5))
        saveScreenshot(name: "11_RunSettings")
    }

    @MainActor
    func testTemplateAccountToggleAndCancel() {
        let app = XCUIApplication()
        app.launch()
        let tab = app.tabBars.buttons["模板"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15))
        tab.tap()
        let category = app.buttons["templates.category.工具"]
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        if !category.isHittable { app.scrollViews.firstMatch.swipeLeft() }
        category.tap()
        let preview = app.buttons["template.preview.GitHub 账户"]
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        preview.tap()
        let toggle = app.buttons["widget.action.visibility"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        toggle.tap()
        let hidden = expectation(for: NSPredicate(format: "value == %@", "关"), evaluatedWith: toggle)
        wait(for: [hidden], timeout: 5)
        let network = app.switches["template.network"].firstMatch
        XCTAssertTrue(network.waitForExistence(timeout: 5))
        network.tap()
        app.buttons["widget.action.login"].tap()
        XCTAssertTrue(app.secureTextFields["script.field.0"].waitForExistence(timeout: 5))
        saveScreenshot(name: "12_SecureLogin")
        app.buttons["取消"].firstMatch.tap()
        XCTAssertTrue(app.buttons["widget.action.login"].waitForExistence(timeout: 5))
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
