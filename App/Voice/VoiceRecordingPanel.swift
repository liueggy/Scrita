import SwiftUI
import ScritaCore

/// Covers the editor and its buttons without replacing the view that owns
/// the finger. A returning drag immediately restores the partial transcript.
struct VoiceRecordingPanel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    let voice: VoiceComposer
    let accent: Color

    private var cancelling: Bool { voice.draft.phase == .cancelOnLift }
    private var finishing: Bool { voice.draft.phase == .finishing }
    private var tint: Color { cancelling ? .red : accent }
    private var transcript: String {
        if cancelling { return "原草稿会保留" }
        if voice.needsSetup { return "准备离线语音输入" }
        if !voice.preview.isEmpty { return voice.preview }
        return finishing ? "正在识别…" : "正在聆听…"
    }

    var body: some View {
        // Lift the transcript above the finger while leaving the original
        // field in place so the drag and lift stay with its recognizer.
        VStack(spacing: 12) {
            Text(verbatim: transcript)
                .font(.body.weight(.medium))
                .foregroundStyle(cancelling ? Color.secondary : Color.primary)
                .lineLimit(3).truncationMode(.head)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .center)
                .padding(.horizontal, 18)
                .accessibilityIdentifier("voice.preview")
            HStack(spacing: 7) {
                Button { voice.cancel() } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .background(Color(.tertiarySystemFill), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("取消听写")

                VStack(spacing: 3) {
                    if !voice.needsSetup && !cancelling && !finishing {
                        VoiceLevelMeter(volume: voice.level, tint: tint)
                    }
                    HStack(spacing: 4) {
                        if finishing { ProgressView().controlSize(.small) }
                        else if cancelling || voice.needsSetup {
                            Image(systemName: cancelling ? "arrow.uturn.down" : "mic.fill")
                        }
                        Text(voice.status)
                            .font(.caption.weight(.semibold))
                            .minimumScaleFactor(0.85)
                            .lineLimit(2)
                            .accessibilityIdentifier("voice.status")
                    }
                    .foregroundStyle(tint)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                if voice.needsSetup {
                    Color.clear.frame(width: 44, height: 44)
                } else {
                    Text(String(format: "%02d:%02d", voice.seconds / 60, voice.seconds % 60))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 44)
                        .contentTransition(reduceMotion ? .identity : .numericText())
                }
            }
            .padding(.horizontal, 10)
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 158, maxHeight: .infinity)
        .background(tint.opacity(0.065))
        .background(ScritaTheme.cardBackground(isDark: scheme == .dark))
        .contentShape(Rectangle())
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(tint.opacity(0.7)))
        .shadow(color: .black.opacity(scheme == .dark ? 0.22 : 0.06), radius: 12, y: -3)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: cancelling)
    }
}

private struct VoiceLevelMeter: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let volume: Double
    let tint: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let phase = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate * 6
            Canvas { graphics, size in
                let count = 25
                let step = min(size.width / CGFloat(count), 6)
                for i in 0..<count {
                    let offset = Double(i - count / 2)
                    let envelope = 1 - abs(offset) / 15
                    let ripple = 0.58 + 0.42 * cos(phase - offset * 0.81)
                    let amplitude = reduceMotion ? 0.48 : min(1, 0.18 + volume * 1.05)
                    let height = CGFloat(3 + 14 * amplitude * envelope * ripple)
                    let rect = CGRect(x: size.width / 2 + CGFloat(offset) * step - 1.5,
                                      y: (size.height - height) / 2, width: 3, height: height)
                    graphics.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(tint))
                }
            }
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }
}
