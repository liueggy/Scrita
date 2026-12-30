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

    func testGeneralSearchDoesNotGuessAPermissionOrOfferUnrelatedSwitches() {
        let generic = SettingsSearch("权限")
        XCTAssertEqual(generic.pages.first, .system)
        XCTAssertNil(generic.capability)
        XCTAssertTrue(generic.switches.isEmpty)
        for term in ["AI", "aI", "ＡＩ", "await"] {
            let result = SettingsSearch(term)
            XCTAssertNil(result.capability, term)
            XCTAssertFalse(result.pages.contains(.system), term)
        }
        for query in ["模型", "功能开关", "开关", "备份"] {
            XCTAssertTrue(SettingsSearch(query).switches.isEmpty, query)
        }
        XCTAssertEqual(SettingsSearch("await CalendarEvent.today()").capability, .calendar)
        XCTAssertEqual(SettingsSearch("位置权限").capability, .location)
        XCTAssertEqual(SettingsSearch("剪贴板访问").capability, .clipboard)
        XCTAssertEqual(SettingsSearch("联网权限").switches, [.network])
    }

    func testSearchRecognizesGroupTitlesAndCommonTasks() {
        for group in SettingsPage.Group.allCases {
            XCTAssertEqual(SettingsSearch(group.rawValue).pages, SettingsPage.entries(in: group))
        }
        XCTAssertEqual(SettingsSearch("快捷入口").pages, [.voice, .runtime, .tools, .system])
        for term in ["语音下载", "离线语音", "录音权限", "Voice Input", "手势练习"] {
            XCTAssertEqual(SettingsSearch(term).pages.first, .voice, term)
        }
        XCTAssertEqual(SettingsSearch("系统接口与权限").pages.first, .system)
        XCTAssertEqual(SettingsSearch("模型与麦克风").pages.first, .voice)
        XCTAssertEqual(SettingsSearch("AI 工具默认值").pages.first, .tools)
        XCTAssertEqual(SettingsSearch("请求日志").pages.first, .diagnostics)
        XCTAssertEqual(SettingsSearch("ChatGPT登录").pages.first, .account)
        XCTAssertEqual(SettingsSearch("登录认证").pages.first, .account)
        XCTAssertEqual(SettingsSearch("App Group").pages.first, .homeWidget)
        XCTAssertEqual(SettingsSearch("API key").pages.first, .providers)
        XCTAssertEqual(SettingsSearch("自动备份").switches, [.snapshot])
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
