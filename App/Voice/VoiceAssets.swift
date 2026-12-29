import AVFoundation
import Foundation
import Observation

/// One download for the app, shared by the composer setup sheet and Settings.
@Observable @MainActor
final class VoiceAssets {
    static let shared = VoiceAssets()
    nonisolated static let enabledKey = "voice.holdEnabled"
    nonisolated static let languageKey = "voice.chineseScript"

    private(set) var ready = VoiceModelFiles.ready
    private(set) var permission = AVAudioApplication.shared.recordPermission

    func refreshPermission() {
        permission = AVAudioApplication.shared.recordPermission
    }

    func summary(enabled: Bool, language: String) -> String {
        if !enabled { return "已关闭" }
        if let progress {
            return progress >= 1 ? "校验模型中" : "下载中 " + progress.formatted(.percent.precision(.fractionLength(0)))
        }
        guard ready else { return message == nil ? "待下载模型" : "下载未完成" }
        switch permission {
        case .granted: return language == "zh-Hant" ? "繁体 · 就绪" : "简体 · 就绪"
        case .undetermined: return "待授权麦克风"
        default: return "麦克风已关闭"
        }
    }

    private(set) var progress: Double?
    private(set) var message: String?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var job: UUID?

    func install() {
        guard !ready, task == nil else { return }
        let id = UUID()
        job = id
        progress = 0
        message = nil
        task = Task {
            defer {
                ready = VoiceModelFiles.ready
                job = nil
                progress = nil
                task = nil
            }
            do {
                try await VoiceModelFiles.install { value in
                    Task { @MainActor in
                        guard self.job == id else { return }
                        self.progress = max(self.progress ?? 0, min(value, 1))
                    }
                }
            } catch {
                if !Task.isCancelled {
                    message = error is VoiceModelFiles.Failure
                        ? "文件未通过校验，请重新下载。"
                        : "下载未完成，请检查网络和存储空间后重试。"
                }
            }
        }
    }

    func stop() {
        job = nil
        task?.cancel()
    }

    func remove() {
        guard task == nil else { return }
        do {
            if FileManager.default.fileExists(atPath: VoiceModelFiles.base.path) {
                try FileManager.default.removeItem(at: VoiceModelFiles.base)
            }
            ready = false
            message = nil
        } catch {
            message = "删除失败，请稍后重试。"
        }
    }
}
