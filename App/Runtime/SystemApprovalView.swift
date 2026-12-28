import SwiftUI
import ScritaCore

struct SystemApprovalView: View {
    let request: PreviewSystemRequest
    let finish: (String?) -> Void
    @State private var action: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Image(systemName: request.capability.symbol)
                        .font(.system(size: 32, weight: .medium)).foregroundStyle(.tint)
                    Text(request.accessTitle).font(.title2.bold())
                    Text(request.capability.detail).foregroundStyle(.secondary)
                    if let dates = NativeSystem.interval(request) {
                        Text(dates.0.formatted() + " – " + dates.1.formatted()).font(.subheadline)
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
                        Label("结果将交给当前脚本，仅用于本次离线预览。请确认你信任脚本，分享截图前检查内容。",
                              systemImage: "lock.shield")
                            .font(.footnote)
                    }
                    if action != nil {
                        AssistantActivity(label: "正在等待系统响应", accent: .primary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    guard action == nil else { return }
                    action = Task { @MainActor in
                        let payload = await NativeSystem.perform(request)
                        guard !Task.isCancelled else { return }
                        finish(payload)
                    }
                } label: {
                    Text("仅允许这一次").frame(maxWidth: .infinity, minHeight: 38)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("system.allow")
                .disabled(action != nil)
                .padding(.horizontal, 22).padding(.bottom, 12)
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
