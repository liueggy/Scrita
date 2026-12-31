import AVFoundation
import Combine
import SwiftUI
import ScritaCore

struct VoiceInputRow: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(VoiceAssets.enabledKey) private var enabled = true
    @AppStorage(VoiceAssets.languageKey) private var language = "zh-Hans"
    @Bindable var voice: VoiceComposer
    @Bindable var vm: StudioViewModel
    let focus: Binding<Bool>
    let accent: Color

    private var prompt: String {
        if voice.holdPad { return "按住说话" }
        if vm.editingMessageId != nil { return "修改指令后重新发送…" }
        return enabled ? "描述想要的组件，或长按说话…" : "描述想要的组件、交互或视觉细节…"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let message = voice.message {
                HStack {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button { voice.message = nil } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("关闭语音提示")
                }
                .padding(.leading, 6)
            }

            if voice.holdPad && !vm.promptText.isEmpty {
                Text(verbatim: vm.promptText)
                    .font(.subheadline)
                    .lineLimit(2).truncationMode(.head)
                    .padding(.horizontal, 6)
                    .padding(.top, 6)
            }

            // Keep the recognizer and the editor mounted for the entire touch.
            VoicePromptField(
                text: $vm.promptText, focus: focus, prompt: prompt, enabled: enabled && !vm.isGenerating,
                holdPad: voice.holdPad,
                onHold: begin, onMove: voice.move, onLift: voice.lift,
                onCancel: { voice.cancel() }
            )
            .overlay(alignment: .topLeading) {
                if voice.holdPad {
                    Label("按住说话", systemImage: "waveform")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .background(ScritaTheme.cardBackground(isDark: scheme == .dark))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                } else if vm.promptText.isEmpty {
                    Text(prompt)
                        .font(.subheadline)
                        .foregroundStyle(Color(uiColor: .placeholderText))
                        .lineLimit(1)
                        .padding(.leading, 6)
                        .padding(.top, 11)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityActions {
                if enabled && !vm.isGenerating {
                    Button(voice.busy ? "结束听写" : "语音输入") {
                        if voice.busy { voice.lift(0) }
                        else {
                            begin()
                            if voice.needsSetup { voice.lift(0) }
                        }
                    }
                }
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: voice.busy)
        .sheet(isPresented: $voice.setupPresented) { VoiceSetupSheet() }
        .onChange(of: enabled) { _, value in if !value { voice.holdPad = false; voice.cancel() } }
        .onChange(of: focus.wrappedValue) { _, value in if value { voice.holdPad = false } }
        .onChange(of: vm.isGenerating) { _, value in if value { voice.holdPad = false; voice.cancel() } }
        .onChange(of: vm.editingMessageId) { _, _ in voice.cancel() }
        .onChange(of: vm.project?.id) { _, _ in voice.cancel() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { voice.cancel() } }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: DispatchQueue.main)) { info in
            guard voice.busy,
                  let type = info.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  type == AVAudioSession.InterruptionType.began.rawValue else { return }
            voice.cancel(message: "语音输入已中断，原草稿已保留。")
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification).receive(on: DispatchQueue.main)) { info in
            guard voice.busy,
                  let reason = info.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
            voice.cancel(message: "输入设备已断开，原草稿已保留。")
        }
        .onDisappear { voice.cancel() }
    }

    private func begin() {
        guard enabled, scenePhase == .active else { return }
        voice.begin(for: vm, language: language, haptics: store.settings.enableHaptics)
    }
}
