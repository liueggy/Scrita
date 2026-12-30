import XCTest
@testable import ScritaCore

final class StudioPromptTests: XCTestCase {
    func testDraftCarriesOnlyTheSelectedReferenceAndEditingTarget() {
        let target = UUID()
        let reference = Data([11, 33, 55])
        let request = StudioPrompt.draft(text: "  减小标题  ", editing: target, reference: reference)
        XCTAssertEqual(request.editID, target)
        XCTAssertEqual(request.imageBase64, reference.base64EncodedString())
        XCTAssertEqual(request.displayText, "减小标题")
        XCTAssertFalse(request.isRepair)
    }

    func testRepairHasNoComposerImageOrEditTarget() {
        let request = StudioPrompt.repair(instruction: "修复\n日志", label: "修复运行报错")
        XCTAssertNil(request.imageBase64)
        XCTAssertNil(request.editID)
        XCTAssertEqual(request.text, "修复\n日志")
        XCTAssertEqual(request.displayText, "修复运行报错")
        XCTAssertTrue(request.isRepair)
    }

    func testRetryUsesTheOriginalMessage() {
        var original = ChatMessage(role: .user, text: "改成浅色", imageDataBase64: "CQgH")
        let retry = StudioPrompt.retry(original)
        original.imageDataBase64 = "BgUE"
        original.text = "不发送的草稿"
        XCTAssertEqual(retry.editID, original.id)
        XCTAssertEqual(retry.imageBase64, "CQgH")
        XCTAssertEqual(retry.text, "改成浅色")
        XCTAssertFalse(retry.isRepair)
    }
}
