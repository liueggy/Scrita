import AVFoundation
import Observation
import ScritaCore
import SwiftUI

@MainActor @Observable
final class VoiceComposer {
    private(set) var draft = VoiceDraft()
    private(set) var preview = ""
    private(set) var level: Double = 0
    private(set) var seconds = 0
    private(set) var needsSetup = false
    var holdPad = false
    var setupPresented = false
    var message: String?

    @ObservationIgnored private var capture: VoiceCapture?
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var finalAtLimit: String?
    @ObservationIgnored private var haptics = false
    @ObservationIgnored private weak var model: StudioViewModel?

    var busy: Bool { draft.phase != .idle }

    var canDictate: Bool {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-testVoiceGesture") { return true }
        #endif
        return VoiceAssets.shared.ready && AVAudioApplication.shared.recordPermission == .granted
    }

    var status: String {
        if draft.phase == .cancelOnLift { return "松手取消 · 滑回继续" }
        if needsSetup { return "松手设置语音 · 上滑取消" }
        if draft.phase == .finishing { return "正在整理文字…" }
        if seconds >= VoiceDraft.maximumSeconds { return "已到时限 · 松手填入或上滑取消" }
        return "松手填入 · 上滑取消"
    }

    func begin(for vm: StudioViewModel, language: String, haptics: Bool) {
        // A running answer has already captured its request. Dictation can
        // prepare the next draft while this reply is still streaming.
        guard let id = draft.begin(text: vm.promptText) else { return }
        self.model = vm
        self.haptics = haptics
        message = nil
        ScritaHaptics.medium(enabled: haptics)
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-testVoiceGesture") {
            if ProcessInfo.processInfo.arguments.contains("-testVoicePanel") {
                seconds = 6
                receive(.partial("把阅读目标改成每天九次，锁屏只显示剩余次数。", 0.72), for: id)
            } else {
                receive(.partial("测试语音草稿", 0.4), for: id)
            }
            return
        }
        #endif
        guard canDictate else {
            // Don't start recording from a permission/download callback after release.
            needsSetup = true
            return
        }
        do {
            let capture = VoiceCapture()
            self.capture = capture
            try capture.start(language: language) { [weak self] output in
                self?.receive(output, for: id)
            }
            timer = Task { [weak self] in
                for value in 1...VoiceDraft.maximumSeconds {
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                    guard let self, self.draft.id == id, self.draft.phase != .finishing else { return }
                    self.seconds = value
                    if value == VoiceDraft.maximumSeconds { self.capture?.finish() }
                }
            }
        } catch { cancel(message: "麦克风暂时不可用，请检查输入设备后重试。") }
    }

    func move(_ offset: Double) {
        let before = draft.phase
        draft.move(verticalOffset: offset)
        if before != draft.phase { ScritaHaptics.selection(enabled: haptics) }
    }

    func lift(_ offset: Double) {
        guard busy, draft.phase != .finishing else { return }
        guard let id = draft.lift(verticalOffset: offset) else { cancel(); return }
        timer?.cancel()
        if needsSetup {
            cancel()
            setupPresented = true
            return
        }
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-testVoiceGesture") {
            receive(.final(preview), for: id)
            return
        }
        #endif
        if let text = finalAtLimit {
            receive(.final(text), for: id)
        } else if seconds < VoiceDraft.maximumSeconds {
            capture?.finish()
        }
    }

    func cancel(message: String? = nil) {
        draft.cancel()
        timer?.cancel()
        timer = nil
        capture?.cancel()
        capture = nil
        model = nil
        finalAtLimit = nil
        seconds = 0
        needsSetup = false
        preview = ""
        level = 0
        self.message = message
    }

    private func receive(_ output: VoiceOutput, for token: UUID) {
        guard draft.id == token, let model else { return }
        switch output {
        case .failed:
            cancel(message: "听写未完成。请重试，或在「语音输入」中重新下载模型。")
        case .partial(let text, let volume):
            preview = text
            level = volume
        case .final(let text):
            if draft.phase != .finishing {
                finalAtLimit = text
                preview = text
                return
            }
            guard let merged = draft.commit(text, for: token, currentText: model.promptText) else {
                let empty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                cancel(message: empty ? "没有听清，请按住输入框再试一次。" : "草稿已修改，已保留你的文字。")
                return
            }
            model.promptText = merged
            holdPad = false
            cancel()
            ScritaHaptics.light(enabled: haptics)
        }
    }
}
