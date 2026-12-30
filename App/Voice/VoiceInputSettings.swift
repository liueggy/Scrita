import AVFoundation
import SwiftUI
import UIKit

/// Shared by the settings hub, composer and first use.
struct VoicePreferencesView: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @AppStorage(VoiceAssets.enabledKey) private var enabled = true
    @AppStorage(VoiceAssets.languageKey) private var language = "zh-Hans"
    @State private var confirmRemoval = false
    private let assets = VoiceAssets.shared

    var body: some View {
        Form {
            Section { VoicePractice() }
            Section {
                PreferenceToggle(.hold)
                if enabled {
                    Picker("识别文字", selection: $language) {
                        Text("简体中文").tag("zh-Hans")
                        Text("繁體中文").tag("zh-Hant")
                    }
                    .accessibilityIdentifier("voice.language")
                }
            }
            if enabled {
                Section {
                    if let progress = assets.progress {
                        ProgressView(value: progress) {
                            Text(progress < 1 ? "正在下载中文模型" : "正在校验模型")
                        } currentValueLabel: {
                            Text(progress, format: .percent.precision(.fractionLength(0)))
                        }
                        Button("取消下载") { assets.stop() }
                            .accessibilityIdentifier("voice.stopDownload")
                    } else if !assets.ready {
                        Button { assets.install() } label: {
                            HStack {
                                Label(assets.message == nil ? "下载中文离线模型" : "重新下载模型",
                                      systemImage: "arrow.down.circle.fill")
                                Spacer()
                                Text("37.4 MiB").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            .frame(minHeight: 36)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("voice.download")
                    } else {
                        Label("中文模型已安装", systemImage: "checkmark.circle.fill")
                        microphone
                    }
                    if let message = assets.message {
                        Text(message).font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("本机识别")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if !assets.ready {
                            Text("首次从 GitHub 下载，简繁共用。安装后再授权麦克风。")
                        }
                        Text("录音不保存、不上传。点发送后才会将文字发给 AI。")
                    }
                }
            }
            Section {
                NavigationLink("开源许可") {
                    ScrollView {
                        Text(licenses).font(.footnote).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding()
                    }
                    .navigationTitle("TinyASR 与 Silero VAD").navigationBarTitleDisplayMode(.inline)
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
            }
        }
        .navigationTitle("语音输入")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { assets.refreshPermission() }
        .onChange(of: phase) { _, next in
            if next == .active { assets.refreshPermission() }
        }
    }

    @ViewBuilder private var microphone: some View {
        switch assets.permission {
        case .granted:
            Label("麦克风已授权，回到对话长按说话", systemImage: "mic.fill")
                .accessibilityIdentifier("voice.ready")
        case .undetermined:
            Button("允许使用麦克风") {
                AVAudioApplication.requestRecordPermission { _ in
                    Task { @MainActor in VoiceAssets.shared.refreshPermission() }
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
            VoicePreferencesView()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { dismiss() }.accessibilityIdentifier("voice.done")
                    }
                }
        }
        // Keep text legible even on top of a high-contrast widget preview.
        .presentationBackground(Color(.systemGroupedBackground))
        .presentationDetents([.fraction(0.83), .large])
        .presentationDragIndicator(.visible)
    }
}
