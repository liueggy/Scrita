import AVFoundation
import Combine
import SwiftUI
import ScritaCore

struct VoiceInputRow: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(VoiceAssets.enabledKey) private var enabled = true
    @AppStorage(VoiceAssets.languageKey) private var language = "zh-Hans"
    @Bindable var voice: VoiceComposer
    @Bindable var vm: StudioViewModel
    let focus: FocusState<Bool>.Binding
    let accent: Color

    private var cancelling: Bool { voice.draft.phase == .cancelOnLift }
    private var prompt: String {
        if vm.editingMessageId != nil { return "修改指令后重新发送…" }
        return enabled ? "描述想要的组件，或长按说话…" : "描述想要的组件、交互或视觉细节…"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if voice.busy {
                banner
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .bottom)))
            } else if let message = voice.message {
                HStack {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button { voice.message = nil } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            .frame(width: 40, height: 40)
                    }
                    .accessibilityLabel("关闭语音提示")
                }
                .padding(.leading, 6)
            }

            if enabled {
                VoicePromptField(
                    text: $vm.promptText, focus: focus, prompt: prompt, enabled: !vm.isGenerating,
                    onHold: begin, onMove: voice.move, onLift: voice.lift,
                    onCancel: { voice.cancel() }
                )
                .overlay(alignment: .topLeading) {
                    if vm.promptText.isEmpty {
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
                .accessibilityAction(named: Text(voice.busy ? "结束听写" : "语音输入")) {
                    if voice.busy { voice.lift(0) }
                    else {
                        begin()
                        if voice.needsSetup { voice.lift(0) }
                    }
                }
            } else {
                TextField(prompt, text: $vm.promptText, axis: .vertical)
                    .font(.subheadline).lineLimit(1...5).focused(focus)
                    .accessibilityIdentifier("assistant.composer")
                    .padding(.horizontal, 6).frame(minHeight: 44, alignment: .leading)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: voice.busy)
        .sheet(isPresented: $voice.setupPresented) { VoiceSetupSheet() }
        .onChange(of: enabled) { _, value in if !value { voice.cancel() } }
        .onChange(of: vm.isGenerating) { _, value in if value { voice.cancel() } }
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

    private var banner: some View {
        let tint = cancelling ? Color.red : accent
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                if cancelling || voice.needsSetup {
                    Image(systemName: cancelling ? "arrow.up.circle.fill" : "mic.fill")
                        .foregroundStyle(tint)
                        .frame(width: 28)
                } else if voice.draft.phase == .finishing {
                    ProgressView().frame(width: 28)
                } else {
                    HStack(spacing: 2) {
                        ForEach(0..<5, id: \.self) { i in
                            Capsule().fill(tint)
                                .frame(width: 3, height: 4 + CGFloat(voice.level) * CGFloat(19 - 5 * abs(i - 2)))
                        }
                    }
                    .frame(width: 28, height: 26)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.11), value: voice.level)
                    .accessibilityHidden(true)
                }
                Text(voice.status)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(tint)
                    .accessibilityIdentifier("voice.status")
                Spacer(minLength: 0)
                if !voice.needsSetup {
                    Text(String(format: "%02d:%02d", voice.seconds / 60, voice.seconds % 60))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                Button { voice.cancel() } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("取消听写")
            }
            if !voice.preview.isEmpty && !cancelling {
                Text(voice.preview)
                    .font(.subheadline)
                    .lineLimit(2).truncationMode(.head)
                    .accessibilityIdentifier("voice.preview")
            }
        }
        .padding(.leading, 10).padding(.trailing, 4).padding(.vertical, 6)
        .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: cancelling)
    }
}
