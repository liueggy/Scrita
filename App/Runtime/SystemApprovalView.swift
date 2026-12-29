import SwiftUI
import ScritaCore

struct SystemApprovalView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    let request: PreviewSystemRequest
    let finish: (String?) -> Void
    @State private var action: Task<Void, Never>?

    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ScritaIconBadge(symbol: request.capability.symbol, tint: accent, size: 46)
                    Text(request.accessTitle)
                        .font(.title2.bold())
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                    Text(request.capability.detail)
                        .font(.subheadline)
                        .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                    if let dates = NativeSystem.interval(request) {
                        Text(dates.0.formatted() + " – " + dates.1.formatted())
                            .font(.caption.monospaced())
                            .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(ScritaTheme.subtleFill(isDark: isDark), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    if request.operation == .notification || request.operation == .clipboardWrite {
                        VStack(alignment: .leading, spacing: 8) {
                            if let title = request.title { Text(verbatim: title).font(.headline) }
                            Text(verbatim: request.text ?? "").font(.body)
                            if request.operation == .notification {
                                Text(request.trigger.map { Date(timeIntervalSince1970: $0 / 1000).formatted() } ?? "约 5 秒后")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .scritaCardSurface()
                    }
                    if request.readsPrivateData {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "lock.shield")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(accent)
                                .padding(.top, 2)
                            Text("结果将交给当前脚本，仅用于本次离线预览。请确认你信任脚本，分享截图前检查内容。")
                                .font(.footnote)
                                .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .scritaCardSurface(cornerRadius: 14, elevated: false)
                    }
                    if action != nil {
                        AssistantActivity(label: "正在等待系统响应", accent: accent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
            }
            .background(ScritaTheme.canvasBackground(isDark: isDark))
            .safeAreaInset(edge: .bottom) {
                Button {
                    guard action == nil else { return }
                    action = Task { @MainActor in
                        let payload = await NativeSystem.perform(request)
                        guard !Task.isCancelled else { return }
                        finish(payload)
                    }
                } label: {
                    Text("仅允许这一次")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(accent, in: Capsule())
                }
                .buttonStyle(.scritaPressable)
                .accessibilityIdentifier("system.allow")
                .disabled(action != nil)
                .padding(.horizontal, 22)
                .padding(.bottom, 12)
            }
            .navigationTitle("系统请求")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { action?.cancel(); finish(nil) }
                        .accessibilityIdentifier("system.cancel")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onDisappear { action?.cancel() }
    }
}
