import AVFoundation
import SwiftUI
import UIKit

/// Shared by first-run setup and the existing global feature switches.
struct VoiceInputSettings: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @AppStorage(VoiceAssets.enabledKey) private var enabled = true
    @AppStorage(VoiceAssets.languageKey) private var language = "zh-Hans"
    @State private var permission = AVAudioApplication.shared.recordPermission
    @State private var confirmRemoval = false
    private let assets = VoiceAssets.shared

    var body: some View {
        Section {
            Toggle("长按输入框说话", isOn: $enabled)
                .accessibilityIdentifier("voice.enabled")
                .onChange(of: enabled) { _, value in if !value { assets.stop() } }
            if enabled {
                Picker("识别文字", selection: $language) {
                    Text("简体中文").tag("zh-Hans")
                    Text("繁體中文").tag("zh-Hant")
                }
                .accessibilityIdentifier("voice.language")
                if let progress = assets.progress {
                    ProgressView(value: progress) {
                        Text(progress < 1 ? "正在下载离线模型" : "正在校验模型")
                    } currentValueLabel: {
                        Text(progress, format: .percent.precision(.fractionLength(0)))
                    }
                    Button("取消下载") { assets.stop() }
                        .accessibilityIdentifier("voice.stopDownload")
                } else if !assets.ready {
                    Button("下载中文离线模型 · 37.4 MiB") { assets.install() }
                        .accessibilityIdentifier("voice.download")
                } else {
                    microphone
                }
            }
            if let message = assets.message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
            if assets.ready {
                Button("删除离线模型 · 49.6 MiB", role: .destructive) { confirmRemoval = true }
                    .accessibilityIdentifier("voice.remove")
                    .confirmationDialog("删除后需要重新下载才能使用语音输入。", isPresented: $confirmRemoval,
                                        titleVisibility: .visible) {
                        Button("删除模型", role: .destructive) { assets.remove() }
                        Button("取消", role: .cancel) {}
                    }
            }
            NavigationLink("TinyASR 与 Silero VAD 许可") {
                ScrollView {
                    Text(licenses).font(.footnote).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding()
                }
                .navigationTitle("开源许可").navigationBarTitleDisplayMode(.inline)
            }
        } header: {
            Text("离线语音输入")
        } footer: {
            Text("按住对话输入框说话，松手填入草稿，上滑松手取消。简繁共用一份模型，首次下载会连接 GitHub。录音仅在本机识别，不保存、不上传。点发送后才会将文字发给所选模型。")
        }
        .onAppear { permission = AVAudioApplication.shared.recordPermission }
        .onChange(of: phase) { _, next in
            if next == .active { permission = AVAudioApplication.shared.recordPermission }
        }
    }

    @ViewBuilder private var microphone: some View {
        switch permission {
        case .granted:
            Label("已就绪 · 返回输入框长按说话", systemImage: "checkmark.circle")
                .accessibilityIdentifier("voice.ready")
        case .undetermined:
            Button("允许使用麦克风") {
                AVAudioApplication.requestRecordPermission { _ in
                    Task { @MainActor in permission = AVAudioApplication.shared.recordPermission }
                }
            }
            .accessibilityIdentifier("voice.authorize")
        default:
            Button("前往系统设置开启麦克风") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        }
    }

    private var licenses: String {
        guard let file = Bundle.main.url(forResource: "VoiceLicenses", withExtension: "txt"),
              let text = try? String(contentsOf: file, encoding: .utf8) else {
            return "TinyASR · Apache 2.0\nSilero VAD · MIT"
        }
        return text
    }
}

struct VoiceSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form { VoiceInputSettings() }
                .navigationTitle("语音输入")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { dismiss() }.accessibilityIdentifier("voice.done")
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
