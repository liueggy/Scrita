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

            // Switch to Code tab (Runestone Tree-sitter JS editor + v4 IDE toolbar)
            let codeTab = app.buttons["studio.tab.code"].firstMatch
            if codeTab.waitForExistence(timeout: 5) {
                codeTab.tap()
                sleep(1)
                saveScreenshot(name: "03_StudioCode")
            }

            // Switch to Inspector tab (Telemetry / Console / Sandbox / Preflight)
            let inspectorTab = app.buttons["studio.tab.inspector"].firstMatch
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
    func testLibraryTopTapKeepsSearchBelowTitle() {
        let app = XCUIApplication()
        app.launch()
        let nav = app.navigationBars["组件"]
        let search = app.textFields["library.search"]
        XCTAssertTrue(nav.waitForExistence(timeout: 15))
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        let server = app.buttons["服务器监控"].firstMatch
        XCTAssertTrue(server.waitForExistence(timeout: 8))
        server.swipeUp()
        // Tap the status bar, then the navigation title as in a scroll-to-top gesture.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.032)).tap()
        nav.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertGreaterThanOrEqual(search.frame.minY + 1, nav.frame.maxY)
        XCTAssertTrue(search.isHittable)
        search.tap()
        // This control is present only when the native field actually has focus.
        let cancel = app.buttons["library.search.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 12))
        search.typeText("no-such-widget-475")
        XCTAssertTrue(app.staticTexts["未找到组件"].waitForExistence(timeout: 6))
        XCTAssertGreaterThanOrEqual(search.frame.minY + 1, nav.frame.maxY)
        saveScreenshot(name: "16b_LibrarySearchFocused")
        cancel.tap()
        XCTAssertTrue(server.waitForExistence(timeout: 8))
        XCTAssertGreaterThanOrEqual(search.frame.minY + 1, nav.frame.maxY)
        saveScreenshot(name: "16_LibraryAfterTopTap")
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
        let more = app.buttons["studio.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        let gridItem = app.buttons["显示标尺网格"].firstMatch
        if gridItem.waitForExistence(timeout: 5) {
            gridItem.tap()
            saveScreenshot(name: "02b_BlueprintGrid")
            more.tap()
            app.buttons["隐藏标尺网格"].firstMatch.tap()
        }
        more.tap()
        app.buttons["放大预览"].firstMatch.tap()
        XCTAssertTrue(app.buttons["返回编辑"].waitForExistence(timeout: 5))
        saveScreenshot(name: "10_ExpandedPreview")
        app.buttons["返回编辑"].firstMatch.tap()
        let access = app.buttons["studio.runSettings"].firstMatch
        XCTAssertTrue(access.waitForExistence(timeout: 8))
        XCTAssertEqual(access.value as? String, "离线")
        access.tap()
        let network = app.switches["studio.network"].firstMatch
        XCTAssertTrue(network.waitForExistence(timeout: 8))
        saveScreenshot(name: "11_RunSettings")
        // Test only the preference. No script runs while it is on.
        tapListSwitch(network, expecting: "1")
        let done = app.buttons["studio.runSettings.done"].firstMatch
        done.tap()
        // The presenting button is outside the accessibility tree until
        // dismissal finishes. Check that transition separately from its value.
        let dismissed = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: done)
        wait(for: [dismissed], timeout: 20)
        XCTAssertTrue(access.waitForExistence(timeout: 10))
        let online = expectation(for: NSPredicate(format: "value == %@", "联网"), evaluatedWith: access)
        wait(for: [online], timeout: 10)
        XCTAssertTrue(access.isHittable)
        saveScreenshot(name: "23_StudioNetwork")
        access.tap()
        XCTAssertTrue(network.waitForExistence(timeout: 8))
        tapListSwitch(network, expecting: "0")
        app.buttons["studio.runtimeDefaults"].tap()
        XCTAssertTrue(app.navigationBars["运行与联网"].waitForExistence(timeout: 8))
        saveScreenshot(name: "24_RuntimeDefaults")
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
    func testStudioLockGuideAndToolPermissions() {
        let app = XCUIApplication()
        app.launch()
        let card = app.buttons["服务器监控"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.tap()
        let tools = app.buttons["assistant.tools"].firstMatch
        XCTAssertTrue(tools.waitForExistence(timeout: 10))
        tools.tap()
        let share = app.switches["assistant.shareSummary"]
        let functions = app.switches["assistant.functionCalling"]
        XCTAssertTrue(functions.waitForExistence(timeout: 6))
        XCTAssertTrue(share.waitForExistence(timeout: 6))
        XCTAssertEqual(functions.value as? String, "0")
        XCTAssertEqual(share.value as? String, "1")
        tapListSwitch(share, expecting: "0")
        tapListSwitch(functions, expecting: "1")
        // Enabling tools must not implicitly re-enable sharing.
        XCTAssertEqual(share.value as? String, "0")
        XCTAssertEqual(functions.value as? String, "1")
        saveScreenshot(name: "13_ToolPermissions")
        app.buttons["assistant.toolDefaults"].tap()
        let defaults = app.switches["features.启用模型函数调用"].firstMatch
        XCTAssertTrue(defaults.waitForExistence(timeout: 8))
        XCTAssertEqual(defaults.value as? String, "0")
        XCTAssertEqual(app.switches["features.共享检查摘要"].firstMatch.value as? String, "1")
        app.navigationBars["AI 工具默认值"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["assistant.tools.done"].waitForExistence(timeout: 8))
        app.buttons["assistant.tools.done"].tap()
        let guide = app.buttons["assistant.start.lock"].firstMatch
        XCTAssertTrue(guide.waitForExistence(timeout: 8))
        guide.tap()
        let choose = app.buttons["assistant.choice.圆形 · 一个关键值"]
        XCTAssertTrue(choose.waitForExistence(timeout: 6))
        choose.tap()
        app.buttons["assistant.previewSelection"].tap()
        let transcript = app.scrollViews["assistant.transcript"]
        let dark = app.buttons["assistant.choice.深色壁纸"]
        XCTAssertTrue(dark.waitForExistence(timeout: 6))
        if !dark.isSelected { dark.tap() }
        // Change one previously initialized option, go back, and verify the
        // guide retained that uncommitted choice as well as the layout.
        let interactive = app.buttons["assistant.choice.组件交互"]
        XCTAssertTrue(interactive.waitForExistence(timeout: 6))
        let previousValue = interactive.isSelected
        interactive.tap()
        let back = app.buttons["assistant.previousLayout"]
        XCTAssertTrue(back.waitForExistence(timeout: 6))
        if !back.isHittable { transcript.swipeUp() }
        let canReturn = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: back)
        wait(for: [canReturn], timeout: 8)
        back.tap()
        XCTAssertTrue(choose.waitForExistence(timeout: 8))
        XCTAssertTrue(choose.isSelected)
        app.buttons["assistant.previewSelection"].tap()
        XCTAssertTrue(interactive.waitForExistence(timeout: 8))
        XCTAssertNotEqual(interactive.isSelected, previousValue)
        XCTAssertTrue(dark.isSelected)
        interactive.tap()
        saveScreenshot(name: "32_LayoutPreferences")
        let apply = app.buttons["assistant.applySettings"]
        if !apply.isHittable { transcript.swipeUp() }
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: apply)
        wait(for: [ready], timeout: 8)
        apply.tap()
        XCTAssertTrue(app.staticTexts["已更新预览"].waitForExistence(timeout: 5))
        let familyPicker = app.buttons["studio.lockFamilies"]
        XCTAssertTrue(familyPicker.waitForExistence(timeout: 6))
        XCTAssertTrue(familyPicker.label.contains("锁屏圆形"))
        saveScreenshot(name: "14_CircularGuide")
        for family in ["锁屏矩形", "锁屏行内"] {
            familyPicker.tap()
            let item = app.buttons[family].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5))
            item.tap()
            let selected = expectation(for: NSPredicate(format: "label CONTAINS %@", family), evaluatedWith: familyPicker)
            wait(for: [selected], timeout: 6)
            saveScreenshot(name: family)
        }
        app.buttons["studio.family.medium"].tap()
    }

    @MainActor
    func testOfflineChoiceDraftDoesNotSend() {
        let app = XCUIApplication()
        app.launch()
        let card = app.buttons["服务器监控"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.tap()
        let menu = app.buttons["assistant.menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        app.buttons["方向选择卡片"].firstMatch.tap()
        let first = app.buttons["assistant.choice.优化锁屏信息层级"]
        XCTAssertTrue(first.waitForExistence(timeout: 6))
        first.tap()
        app.buttons["assistant.choice.添加点击与开关"].tap()
        let use = app.buttons["assistant.useSelection"]
        if !use.isHittable { app.scrollViews["assistant.transcript"].swipeUp() }
        saveScreenshot(name: "15_ChooseDirection")
        use.tap()
        let draft = app.descendants(matching: .any)["assistant.composer"].firstMatch
        let populated = expectation(for: NSPredicate(format: "value CONTAINS %@", "优化锁屏信息层级、添加点击与开关"),
                                    evaluatedWith: draft)
        wait(for: [populated], timeout: 6)
        XCTAssertTrue(app.buttons["发送"].isEnabled)
        XCTAssertFalse(app.buttons["暂停生成"].exists)
        // Opening global settings from the editor must preserve unsent text.
        app.buttons["studio.settings"].firstMatch.tap()
        let done = app.buttons["settings.done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 8))
        done.tap()
        XCTAssertTrue(draft.waitForExistence(timeout: 8))
        XCTAssertTrue((draft.value as? String)?.contains("优化锁屏信息层级、添加点击与开关") == true)
    }

    @MainActor
    func testLibraryDensityAndAccountDiscovery() {
        let app = XCUIApplication()
        app.launch()
        let density = app.buttons["library.density"]
        XCTAssertTrue(density.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["library.new"].isHittable)
        XCTAssertTrue(app.buttons["library.import"].isHittable)
        // A simulator can retain the last layout after a relaunch or interrupted run.
        guard let original = density.value as? String, ["卡片", "紧凑"].contains(original) else {
            XCTFail("组件库没有提供当前布局")
            return
        }
        for layout in [original == "卡片" ? "紧凑" : "卡片", original] {
            density.tap()
            let changed = expectation(for: NSPredicate(format: "value == %@", layout), evaluatedWith: density)
            wait(for: [changed], timeout: 18)
            if layout == "紧凑" {
                XCTAssertTrue(app.buttons["服务器监控"].isHittable)
                saveScreenshot(name: "17_CompactLibrary")
            }
        }
        app.tabBars.buttons["设置"].tap()
        let search = app.textFields["settings.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        search.tap()
        XCTAssertTrue(app.buttons["settings.search.cancel"].waitForExistence(timeout: 12))
        search.typeText("chatgpt")
        let account = app.buttons["settings.ChatGPT"].firstMatch
        XCTAssertTrue(account.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["settings.系统接口"].exists)
        account.tap()
        let login = app.buttons["chatgpt.login"].firstMatch
        XCTAssertTrue(login.waitForExistence(timeout: 8))
        XCTAssertTrue(login.isHittable)
        // Never start a real login or make a model request in automation.
        saveScreenshot(name: "18_ChatGPT")
    }

    @MainActor
    func testSystemConsentAndCancellation() {
        let app = XCUIApplication()
        app.launch()
        let settings = app.tabBars.buttons["设置"]
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        settings.tap()
        let access = app.buttons["settings.系统接口"].firstMatch
        XCTAssertTrue(access.waitForExistence(timeout: 8))
        access.tap()
        let calendar = app.switches["system.toggle.calendar"].firstMatch
        XCTAssertTrue(calendar.waitForExistence(timeout: 8))
        XCTAssertEqual(calendar.value as? String, "0")
        XCTAssertEqual(app.switches["system.toggle.device"].firstMatch.value as? String, "1")
        saveScreenshot(name: "19_SystemSettings")
        tapListSwitch(calendar, expecting: "1")
        app.buttons["system.demo.calendar"].firstMatch.tap()
        let run = app.buttons["template.run"].firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 8))
        let ready = expectation(for: NSPredicate(format: "label == %@", "应用运行"), evaluatedWith: run)
        wait(for: [ready], timeout: 8)
        run.tap()
        let cancel = app.buttons["system.cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["system.allow"].isHittable)
        saveScreenshot(name: "20_SystemConsent")
        cancel.tap()
        let error = app.staticTexts["template.error"].firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 8))
        XCTAssertTrue(error.label.contains("已取消系统请求"))
        app.buttons["template.close"].firstMatch.tap()
        XCTAssertTrue(calendar.waitForExistence(timeout: 8))
        tapListSwitch(calendar, expecting: "0")
    }

    @MainActor
    private func tapListSwitch(_ control: XCUIElement, expecting value: String) {
        // SwiftUI lists on iOS 26 expose the full row as a switch. Its center
        // is empty space. Aim at the trailing switch itself in this LTR UI.
        XCTAssertTrue(control.isHittable)
        if control.frame.width > 100 {
            control.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
                .withOffset(CGVector(dx: -32, dy: 0)).tap()
        } else {
            control.tap()
        }
        let changed = expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: control)
        wait(for: [changed], timeout: 6)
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
