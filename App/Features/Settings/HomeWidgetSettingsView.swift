import SwiftUI
import ScritaCore

struct HomeWidgetSettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var status = WidgetBridgeService.shared.status()
    @State private var notice: String?

    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MM-dd HH:mm:ss"
        return df
    }()

    var body: some View {
        List {
            Section {
                HStack(spacing: 10) {
                    Image(systemName: status.isConnected ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .font(.title3)
                        .foregroundStyle(status.isConnected ? Color.green : Color.orange)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(status.isConnected ? "App Group 已连通" : "仅内置模板模式")
                            .font(.headline)
                        Text(status.isConnected ? "自建组件与预览快照会自动同步到桌面" : "未检测到可用的共享容器，桌面仅运行内置模板")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 4)

                LabeledContent("主应用包名") {
                    Text(status.mainBundleID)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if let groupID = status.activeGroupID {
                    LabeledContent("当前 App Group") {
                        Text(groupID)
                            .font(.caption.monospaced())
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                    }
                }
                LabeledContent("描述文件声明") {
                    if status.profileAppGroups.isEmpty {
                        Text("未在描述文件中检测到")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(status.profileAppGroups.joined(separator: "\n"))
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                            .textSelection(.enabled)
                    }
                }
                LabeledContent("已同步组件") {
                    Text("\(status.syncedWidgetCount) 个")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if let lastSyncedAt = status.lastSyncedAt {
                    LabeledContent("上次同步") {
                        Text(Self.dateFormatter.string(from: lastSyncedAt))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("共享容器状态")
            }

            Section {
                Button {
                    WidgetBridgeService.shared.syncCatalog(
                        projects: store.projects,
                        allowLiveNetwork: store.settings.allowLiveNetwork
                    )
                    status = WidgetBridgeService.shared.status()
                    ScritaHaptics.success(enabled: store.settings.enableHaptics)
                    notice = status.isConnected
                        ? "已同步 \(status.syncedWidgetCount) 个组件并请求刷新桌面。"
                        : "已请求刷新桌面（当前未连通 App Group，仅内置模板生效）。"
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.subheadline.weight(.semibold))
                        Text("立即同步并刷新桌面组件")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(accent)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .center)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("homewidget.sync")

                if let notice {
                    Text(notice)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                stepRow(
                    number: "1",
                    title: "添加到桌面或锁屏",
                    detail: "长按 iPhone 桌面或锁屏 → 点「+」→ 搜索「Scrita」添加组件；长按组件选择「编辑小组件」可切换任意项目与是否允许联网刷新。"
                )
                stepRow(
                    number: "2",
                    title: "第三方 P12 证书签名要点",
                    detail: "使用轻松签、Feather、ESign 等工具签名时，请不要移除插件/扩展，保持 ScritaWidget.appex 与主 App 同步签名。"
                )
                stepRow(
                    number: "3",
                    title: "App Group 自动探测",
                    detail: "若描述文件包含 App Groups，Scrita 会自动读取描述文件并同步自建组件；若不含 App Groups，桌面仍可使用内置模板，自定义脚本可通过「导出到 Scriptable」使用。"
                )
            } header: {
                Text("添加与自签说明")
            }
        }
        .scrollContentBackground(.hidden)
        .background(ScritaTheme.canvasBackground(isDark: isDark))
        .navigationTitle("桌面组件")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            status = WidgetBridgeService.shared.status()
        }
    }

    private func stepRow(number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption2.monospacedDigit().weight(.bold))
                .foregroundStyle(ScritaTheme.inkOnPrimary(isDark: isDark))
                .frame(width: 20, height: 20, alignment: .center)
                .background(accent, in: Circle())
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
        .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] }
    }
}
