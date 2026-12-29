import CTinyASR
import Foundation
import ScritaCore

/// All methods and destruction happen on one serial speech queue. A session
/// borrows its models and owns every returned C string until the next call.
final class TinyASRStream {
    enum Failure: Error { case unsupportedVersion, invalidModel, invalidLanguage, decoding }
    private let models: OpaquePointer
    private let session: OpaquePointer
    private var transcript = VoiceTranscript()

    init(model: URL, vad: URL, language: String, lowPower: Bool = false) throws {
        guard tinyasr_version() == 10 else { throw Failure.unsupportedVersion }
        guard let models = tinyasr_load_file(model.path, vad.path, nil, 0) else {
            throw Failure.invalidModel
        }
        tinyasr_set_threads(models, 2)
        // Reduce intermediate passes on a warm or power-constrained device.
        // Both modes still use beam 4 when finalizing the utterance.
        guard let session = tinyasr_session_new(models, language, nil, 4, lowPower ? 1 : 0, nil, 0) else {
            tinyasr_free(models)
            throw Failure.invalidLanguage
        }
        // Static product vocabulary only. Never supply drafts, logs or conversation history.
        let vocabulary = language == "zh-Hant"
            ? "小組件 桌面組件 鎖屏 倒數日 背景 深色模式 專注計數 進度條 漸層色 圓角 間距 字體"
            : "小组件 桌面组件 锁屏 倒数日 背景 深色模式 专注计数 进度条 渐变色 圆角 间距 字体"
        tinyasr_session_set_context(session, vocabulary, nil, nil, 0)
        self.models = models
        self.session = session
    }

    deinit {
        tinyasr_session_free(session)
        tinyasr_free(models)
    }

    /// 16 kHz mono Float32, already normalized by the audio converter.
    func push(_ pcm: UnsafeBufferPointer<Float>) throws -> String {
        if !pcm.isEmpty {
            try consume(tinyasr_session_push(session, pcm.baseAddress, pcm.count))
        }
        return transcript.displayText
    }

    func finish() throws -> String {
        try consume(tinyasr_session_finish(session))
        return transcript.committed
    }

    private func consume(_ string: UnsafePointer<CChar>?) throws {
        guard let string else { throw Failure.decoding }
        let bytes = Data(bytes: string, count: strlen(string))
        try transcript.consume(bytes)
    }
}
