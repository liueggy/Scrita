import SwiftUI
import ScritaCore

/// A gesture rehearsal only. Never creates a VoiceComposer, starts audio,
/// requests access or reads a conversation.
struct VoicePractice: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var draft = VoiceDraft()
    @State private var outcome: String?

    private var cancelling: Bool { draft.phase == .cancelOnLift }
    private var tint: Color {
        cancelling ? .red : store.accentColor(isDark: scheme == .dark)
    }

    private var prompt: String {
        switch draft.phase {
        case .listening: return "松手填入 · 上滑取消"
        case .cancelOnLift: return "松手取消 · 滑回继续"
        default: return "按住这里试试"
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("手势练习").font(.headline)
                Spacer()
                Label("不录音", systemImage: "mic.slash")
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            Label(prompt, systemImage: cancelling ? "arrow.uturn.down" : draft.id == nil ? "hand.tap" : "waveform")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(tint.opacity(draft.id == nil ? 0.09 : 0.16), in: RoundedRectangle(cornerRadius: 15))
                .overlay { PracticeSurface(onGesture: respond) }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: draft.phase)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("练习长按和上滑，麦克风不会开启")
                .accessibilityIdentifier("voice.practice")
            Text(outcome ?? "松手填入草稿，上滑松手取消")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .accessibilityIdentifier("voice.practiceResult")
        }
        .padding(.vertical, 6)
    }

    private func respond(_ event: VoiceHoldTracker.Event) {
        switch event {
        case .hold:
            _ = draft.begin(text: "")
            outcome = nil
            ScritaHaptics.medium(enabled: store.settings.enableHaptics)
        case .move(let distance):
            let previous = draft.phase
            draft.move(verticalOffset: distance)
            if previous != draft.phase { ScritaHaptics.selection(enabled: store.settings.enableHaptics) }
        case .lift(let distance):
            let cancelled = draft.lift(verticalOffset: distance) == nil
            draft.cancel()
            outcome = cancelled ? "取消成功，原草稿会保留" : "松手成功，文字会填入草稿"
            ScritaHaptics.light(enabled: store.settings.enableHaptics)
        case .cancel:
            draft.cancel()
            outcome = nil
        }
    }
}

private struct PracticeSurface: UIViewRepresentable {
    let onGesture: (VoiceHoldTracker.Event) -> Void
    func makeCoordinator() -> VoiceHoldTracker { VoiceHoldTracker(send: onGesture) }
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.addGestureRecognizer(context.coordinator.gesture)
        return view
    }
    func updateUIView(_ view: UIView, context: Context) { context.coordinator.send = onGesture }
}
