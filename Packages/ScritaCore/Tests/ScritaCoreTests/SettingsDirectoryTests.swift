import XCTest
@testable import ScritaCore

final class SettingsDirectoryTests: XCTestCase {
    func testEveryDestinationHasASingleHomeAndSearchRoute() {
        let entries = SettingsPage.Group.allCases.flatMap { SettingsPage.entries(in: $0) } + [.switches]
        XCTAssertEqual(entries.count, SettingsPage.allCases.count)
        XCTAssertEqual(Set(entries), Set(SettingsPage.allCases))
        XCTAssertEqual(SettingsPage.entries(in: .shortcuts), [.voice, .runtime, .tools, .system])
        for entry in entries {
            XCTAssertTrue(SettingsSearch(entry.rawValue).pages.contains(entry), entry.rawValue)
        }
    }

    func testTaskAndLegacySearchPaths() {
        for term in [" 麦克风 ", "听写", "長按", "ＴｉｎｙＡＳＲ", "离线 模型", "语音", "mic"] {
            XCTAssertEqual(SettingsSearch(term).pages.first, .voice, term)
        }
        XCTAssertEqual(SettingsSearch(" CHAT gPt ").pages, [.account])
        XCTAssertEqual(SettingsSearch("apikey").pages.first, .providers)
        XCTAssertEqual(SettingsSearch("功能开关").pages.first, .switches)
        XCTAssertEqual(SettingsSearch("外观与主题").pages.first, .appearance)
        XCTAssertTrue(SettingsSearch("编辑器与预览").pages.contains(.runtime))
        XCTAssertTrue(SettingsSearch("编辑器与预览").pages.contains(.editor))
        XCTAssertFalse(SettingsSearch(" \n　").isActive)
        XCTAssertTrue(SettingsSearch("no-such-feature-392").pages.isEmpty)
        XCTAssertTrue(SettingsSearch("no-such-feature-392").switches.isEmpty)
    }

    func testWholeKeywordsComeBeforeIncidentalMatches() {
        XCTAssertEqual(SettingsSearch("模型").pages.first, .providers)
        XCTAssertEqual(SettingsSearch("麦克风权限").pages.first, .voice)
        XCTAssertEqual(SettingsSearch("锁屏").pages.first, .homeWidget)
        XCTAssertEqual(SettingsSearch("权限").pages.first, .system)
        XCTAssertEqual(SettingsSearch("登录").pages.first, .account)
        XCTAssertTrue(SettingsSearch("登录").switches.isEmpty)
        XCTAssertTrue(SettingsSearch("麦克风权限").switches.isEmpty)
        XCTAssertEqual(SettingsSearch("模型下载").pages.first, .voice)
    }

    func testSearchCanReachTheExactSwitchAndItsContext() {
        for toggle in SettingsSwitch.allCases {
            let result = SettingsSearch(toggle.rawValue)
            XCTAssertTrue(result.switches.contains(toggle), toggle.rawValue)
            XCTAssertTrue(result.pages.contains(toggle.page), toggle.rawValue)
        }
        XCTAssertEqual(SettingsSearch("省Token").switches, [.saver])
        XCTAssertEqual(SettingsSearch("自动预览").switches, [.autoPreview])
        XCTAssertEqual(SettingsSearch("sSe").switches, [.stream])
        XCTAssertEqual(SettingsSearch("函数调用").switches, [.functions])
        XCTAssertEqual(SettingsSearch("network").switches, [.network])
        XCTAssertEqual(SettingsSearch("长按说话").switches, [.hold])
        XCTAssertTrue(SettingsSearch("麦克风").switches.isEmpty)
    }

    func testSystemSearchOnlyNavigatesToPermission() {
        for capability in SystemCapability.allCases {
            let result = SettingsSearch(capability.title)
            XCTAssertEqual(result.capability, capability)
            XCTAssertTrue(result.pages.contains(.system))
        }
        XCTAssertEqual(SettingsSearch("Pasteboard").capability, .clipboard)
        XCTAssertEqual(SettingsSearch("本地通知").capability, .notification)
        XCTAssertEqual(SettingsSearch("定位").capability, .location)
        XCTAssertEqual(SettingsSearch("电量").capability, .device)
        XCTAssertEqual(SettingsSearch("日程").capability, .calendar)
        XCTAssertEqual(SettingsSearch("待办").capability, .reminders)
        XCTAssertEqual(SettingsSearch("theme").pages, [.appearance])
        XCTAssertTrue(SettingsSearch("日历").switches.isEmpty)
    }

    func testGlobalDefaultsHaveSeparateStorageAndDoNotGrantPermissions() throws {
        let context: Set<SettingsSwitch> = [.summary, .functions, .interactions, .dialogs]
        XCTAssertEqual(Set(SettingsSwitch.allCases.filter(\.isSessionDefault)), context)
        XCTAssertNil(SettingsSwitch.hold.keyPath)
        let keys = SettingsSwitch.allCases.compactMap(\.keyPath)
        XCTAssertEqual(Set(keys).count, SettingsSwitch.allCases.count - 1)
        let initial = AppSettings()
        for option in SettingsSwitch.allCases where option != .hold {
            var modified = initial
            let path = try XCTUnwrap(option.keyPath)
            modified[keyPath: path].toggle()
            XCTAssertEqual(modified.studio.system, initial.studio.system)
            XCTAssertEqual(keys.filter { modified[keyPath: $0] != initial[keyPath: $0] }, [path])
            let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(modified))
            XCTAssertEqual(decoded, modified)
        }
    }
}
