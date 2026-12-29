import Foundation
import XCTest
@testable import ScritaCore

final class VoiceDraftTests: XCTestCase {
    func testLiftAppendsOnceAndNeverAppliesPartialText() throws {
        var draft = VoiceDraft()
        let id = try XCTUnwrap(draft.begin(text: "原稿"))
        XCTAssertNil(draft.begin(text: "另一次按住"))
        XCTAssertNil(draft.commit("临时文字", for: id, currentText: "原稿"))
        XCTAssertEqual(draft.lift(verticalOffset: -20), id)
        XCTAssertNil(draft.lift(verticalOffset: 0))
        XCTAssertEqual(draft.commit(" 目标八次。 ", for: id, currentText: "原稿"), "原稿\n目标八次。")
        XCTAssertEqual(draft.phase, .idle)
        XCTAssertNil(draft.commit("重复", for: id, currentText: "原稿"))
        XCTAssertNil(draft.id)
    }

    func testUpwardReleaseDiscardsAndLateResultCannotChangeNextDraft() throws {
        var draft = VoiceDraft()
        let first = try XCTUnwrap(draft.begin(text: "原稿"))
        draft.move(verticalOffset: -63)
        XCTAssertEqual(draft.phase, .listening)
        draft.move(verticalOffset: -64)
        XCTAssertEqual(draft.phase, .cancelOnLift)
        draft.move(verticalOffset: -50)
        XCTAssertEqual(draft.phase, .cancelOnLift)
        XCTAssertNil(draft.lift(verticalOffset: -54))
        let second = try XCTUnwrap(draft.begin(text: "新稿"))
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(draft.lift(verticalOffset: 20), second)
        XCTAssertNil(draft.commit("旧识别结果", for: first, currentText: "原稿"))
        XCTAssertEqual(draft.commit("新结果", for: second, currentText: "新稿"), "新稿\n新结果")
    }

    func testMovingBackCanResumeAndFinalLocationCounts() throws {
        var draft = VoiceDraft()
        let id = try XCTUnwrap(draft.begin(text: ""))
        draft.move(verticalOffset: -100)
        draft.move(verticalOffset: -40)
        XCTAssertEqual(draft.phase, .listening)
        XCTAssertEqual(draft.lift(verticalOffset: -20), id)
        XCTAssertEqual(draft.commit("你好", for: id, currentText: ""), "你好")
        _ = draft.begin(text: "")
        XCTAssertNil(draft.lift(verticalOffset: -80))
        XCTAssertEqual(draft.phase, .idle)
    }

    func testInterruptionDuringRecordingAndFinalizing() throws {
        for finishing in [false, true] {
            var draft = VoiceDraft()
            let id = try XCTUnwrap(draft.begin(text: "保留"))
            if finishing { _ = draft.lift(verticalOffset: 0) }
            draft.cancel()
            XCTAssertNil(draft.commit("迟到的结果", for: id, currentText: "保留"))
            XCTAssertEqual(draft.phase, .idle)
        }
    }

    func testEditedDraftAndSilenceArePreserved() throws {
        var draft = VoiceDraft()
        for (current, result) in [("手动编辑", "语音"), ("原稿", "  \n ")] {
            let id = try XCTUnwrap(draft.begin(text: "原稿"))
            _ = draft.lift(verticalOffset: 0)
            XCTAssertNil(draft.commit(result, for: id, currentText: current))
            XCTAssertEqual(draft.phase, .idle)
        }
        let id = try XCTUnwrap(draft.begin(text: "原稿\n"))
        _ = draft.lift(verticalOffset: 0)
        XCTAssertEqual(draft.commit("继续", for: id, currentText: "原稿\n"), "原稿\n继续")
    }

    func testStreamingHypothesesAndCommitReplacement() throws {
        var transcript = VoiceTranscript()
        try transcript.consume(Data(#"[{"type":"partial","open":[{"text":"到"}],"tail":[{"text":"数","join":true}]}]"#.utf8))
        XCTAssertEqual(transcript.preview, "到数")
        XCTAssertEqual(transcript.committed, "")
        try transcript.consume(Data(#"[{"type":"partial","open":[{"text":"倒数日"}],"tail":[]}]"#.utf8))
        XCTAssertEqual(transcript.preview, "倒数日")
        try transcript.consume(Data(#"[{"type":"commit","words":[{"text":"倒数日"}]},{"type":"eou","p":0.9}]"#.utf8))
        try transcript.consume(Data(#"[{"type":"commit","words":[{"text":"组件","join":true}]}]"#.utf8))
        XCTAssertEqual(transcript.committed, "倒数日组件")
        try transcript.consume(Data(#"[{"type":"replace","words":[{"text":"Home"},{"text":"widget"}]}]"#.utf8))
        XCTAssertEqual(transcript.committed, "Home widget")
        XCTAssertThrowsError(try transcript.consume(Data("broken".utf8)))
        XCTAssertEqual(transcript.preview, "Home widget")
    }
}
