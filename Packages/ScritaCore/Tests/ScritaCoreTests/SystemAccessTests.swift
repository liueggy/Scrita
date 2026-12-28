import Foundation
import XCTest
@testable import ScritaCore

final class SystemAccessTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testOldAndPartialSettingsMigrateIndependently() throws {
        func restore(_ json: String) throws -> AppSettings {
            try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        }
        let old = try restore(#"{"enableHaptics":false,"editorFontSize":20,"allowLiveNetwork":false}"#)
        XCTAssertFalse(old.enableHaptics)
        XCTAssertFalse(old.allowLiveNetwork)
        XCTAssertEqual(old.editorFontSize, 20)
        XCTAssertEqual(old.studio, StudioPreferences())
        XCTAssertEqual(old.studio.system, [.device])
        XCTAssertFalse(old.studio.functionCalling)
        let migrated = try restore(#"{"editorFontSize":18,"studio":{"system":["calendar","other"],"shareSummary":false}}"#)
        XCTAssertEqual(migrated.editorFontSize, 18)
        XCTAssertTrue(migrated.studio.animatedEntrance)
        XCTAssertTrue(migrated.studio.interactions)
        XCTAssertFalse(migrated.studio.shareSummary)
        XCTAssertEqual(migrated.studio.system, [.calendar])
        XCTAssertTrue(try restore(#"{"studio":{"system":[]}}"#).studio.system.isEmpty)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(migrated)), migrated)
    }

    func testSystemRequestsAreBoundedAndTyped() throws {
        let calendar = try XCTUnwrap(PreviewSystemRequest.parse(
            #"{"operation":"calendarBetween","start":1800000000000,"end":1800604800000}"#, now: now))
        XCTAssertEqual(calendar.capability, .calendar)
        XCTAssertTrue(calendar.readsPrivateData)
        let notification = try XCTUnwrap(PreviewSystemRequest.parse(
            #"{"operation":"notification","title":"提醒","trigger":1800000001000}"#, now: now))
        XCTAssertFalse(notification.readsPrivateData)
        XCTAssertEqual(notification.capability, .notification)
        for raw in [
            #"{"operation":"invalid"}"#,
            #"{"operation":"calendarBetween","start":1800000000000,"end":1800604800001}"#,
            #"{"operation":"calendarBetween","start":1800000000000,"end":1800000000000}"#,
            #"{"operation":"calendarBetween","start":0,"end":1}"#,
            #"{"operation":"notification","title":"提醒","trigger":1800000000000}"#,
            #"{"operation":"notification","title":"提醒","trigger":1802592000001}"#,
            #"{"operation":"notification","title":"   "}"#,
            #"{"operation":"clipboardWrite","text":""}"#,
            #"{"operation":"clipboardWrite","text":"\#(String(repeating: "x", count: 4001))"}"#,
            #"{"operation":"haptic","text":"\#(String(repeating: "x", count: 32768))"}"#
        ] {
            XCTAssertNil(PreviewSystemRequest.parse(raw, now: now))
        }
    }

    func testPrivateReadBlocksNetworkAndSubsequentWritesOnlyWhenDelivered() throws {
        let enabled = Set(SystemCapability.allCases)
        let copy = try XCTUnwrap(PreviewSystemRequest.parse(#"{"operation":"clipboardWrite","text":"text"}"#))
        let access = try XCTUnwrap(PreviewSystemRequest.parse(#"{"operation":"clipboardRead"}"#))
        var silent = PreviewSystemPolicy(allowed: enabled, interactive: false)
        XCTAssertNotNil(silent.check(access))
        var disabled = PreviewSystemPolicy(interactive: true)
        XCTAssertNotNil(disabled.check(access))
        var online = PreviewSystemPolicy(allowed: enabled, interactive: true, online: true)
        for name in ["calendarToday", "calendarTomorrow", "remindersToday", "remindersIncomplete", "location", "clipboardRead"] {
            let read = try XCTUnwrap(PreviewSystemRequest.parse(#"{"operation":"\#(name)"}"#))
            XCTAssertTrue(read.readsPrivateData)
            XCTAssertNotNil(online.check(read))
        }
        var offline = PreviewSystemPolicy(allowed: enabled, interactive: true)
        XCTAssertNil(offline.check(access))
        // A dismissal has no data and doesn't taint the current preview.
        XCTAssertFalse(offline.privateRead)
        XCTAssertNil(offline.check(copy))
        XCTAssertNil(offline.check(access))
        offline.markDelivered(access)
        XCTAssertTrue(offline.privateRead)
        XCTAssertNotNil(offline.check(copy))
        XCTAssertNil(offline.check(access))
    }

    func testSystemBudgetsResetForEachRun() throws {
        let bell = try XCTUnwrap(PreviewSystemRequest.parse(#"{"operation":"notification","title":"Text"}"#))
        let tap = try XCTUnwrap(PreviewSystemRequest.parse(#"{"operation":"haptic"}"#))
        for _ in 0..<2 {
            var policy = PreviewSystemPolicy(allowed: [.notification, .haptics], interactive: true)
            XCTAssertNil(policy.check(bell))
            XCTAssertNotNil(policy.check(bell))
            for _ in 0..<5 { XCTAssertNil(policy.check(tap)) }
            XCTAssertNotNil(policy.check(tap))
        }
    }

    func testScriptAlertCannotRequestNativePermissions() throws {
        let form = try XCTUnwrap(PreviewPrompt.parse(
            #"{"title":"系统","message":"","actions":[],"fields":[],"system":{"operation":"location"}}"#, allowWeb: true))
        XCTAssertNil(form.system)
        let request = try XCTUnwrap(PreviewSystemRequest.parse(#"{"operation":"location"}"#))
        let prompt = PreviewPrompt(system: request)
        XCTAssertEqual(prompt.system, request)
        XCTAssertEqual(prompt.title, request.accessTitle)
        let stopped = PreviewRun()
        stopped.cancel()
        XCTAssertEqual(stopped.ask(prompt), #"{"index":-1,"values":[]}"#)
    }
}
