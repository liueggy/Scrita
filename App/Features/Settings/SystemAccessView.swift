import SwiftUI
import ScritaCore
import UIKit

struct SystemAccessView: View {
    var focus: SystemCapability? = nil

    // A keyword hit brings the matching permission to the top. It still
    // takes an explicit switch change and the regular runtime consent.
    private var requests: [SystemCapability] {
        guard let focus else { return SystemCapability.allCases }
        return [focus] + SystemCapability.allCases.filter { $0 != focus }
    }

    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @State private var demo: WidgetProject?
    @State private var notice: String?
    @State private var pending = 0
    @State private var confirmCancel = false

    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    private func allowed(_ item: SystemCapability) -> Binding<Bool> {
        Binding(get: { store.settings.studio.system.contains(item) }, set: { enabled in
            if enabled { store.settings.studio.system.insert(item) }
            else { store.settings.studio.system.remove(item) }
            store.persistLocalSettings()
        })
    }

    var body: some View {
        List {
            Section {
                Text("自动预览使用示例数据。开启接口后，点「试运行」再点「应用运行」。除设备状态外，每次调用都需要你的确认。")
                    .font(.subheadline).foregroundStyle(.secondary)
                if !store.settings.studio.dialogs {
                    NavigationLink("脚本表单已关闭，前往「运行与联网」") { RuntimePreferencesView() }
                        .font(.footnote)
                }
                if !store.settings.enableHaptics {
                    NavigationLink("触感反馈已关闭，前往「外观与操作」") { AppearanceSettingsView() }
                        .font(.footnote)
                }
            } footer: {
                Text("读取日历、提醒、位置或剪贴板时必须关闭实时网络。iOS 还会单独询问系统权限。")
            }
            Section("允许脚本请求") {
                ForEach(requests) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(isOn: allowed(item)) {
                            Label(item.title, systemImage: item.symbol)
                        }
                        .accessibilityIdentifier("system.toggle." + item.id)
                        Text(item.detail).font(.caption).foregroundStyle(.secondary)
                        HStack(spacing: 10) {
                            Text(item.api)
                                .font(.caption.monospaced())
                                .foregroundStyle(.primary.opacity(0.85))
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button {
                                demo = WidgetProject(name: item.title + "示例", category: "工具", code: item.example)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 10, weight: .semibold))
                                    Text("试运行")
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundStyle(accent)
                                .padding(.horizontal, 12)
                                .frame(height: 30, alignment: .center)
                                .background(accent.opacity(0.12), in: Capsule())
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .fixedSize()
                            .accessibilityIdentifier("system.demo." + item.id)
                        }
                    }
                    .padding(.vertical, 6)
                    .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] }
                }
            }
            Section {
                if pending > 0 {
                    Button("撤销 \(pending) 条待发送通知", role: .destructive) { confirmCancel = true }
                }
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("打开 iOS 权限设置", destination: url)
                }
            } footer: {
                Text("这里的开关控制 Scrita 脚本。关闭开关不会更改 iOS 权限，也不会撤销已安排的通知。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(ScritaTheme.canvasBackground(isDark: isDark))
        .navigationTitle("系统接口")
        .navigationBarTitleDisplayMode(.inline)
        .task { pending = await NativeSystem.pending().count }
        .sheet(item: $demo, onDismiss: {
            Task { pending = await NativeSystem.pending().count }
        }) { sample in
            TemplatePreviewSheet(template: sample) { family in
                var chosen = sample
                chosen.preferredFamily = family
                let clone = store.cloneTemplate(chosen)
                demo = nil
                notice = "已将“" + clone.name + "”添加到组件页。"
            }
        }
        .confirmationDialog("撤销所有 Scrita 脚本的待发送通知？", isPresented: $confirmCancel) {
            Button("撤销通知", role: .destructive) {
                Task {
                    await NativeSystem.cancelPending()
                    pending = await NativeSystem.pending().count
                }
            }
        }
        .alert("已创建", isPresented: Binding(get: { notice != nil && demo == nil },
                                           set: { if !$0 { notice = nil } })) {
            Button("好") {}
        } message: { Text(notice ?? "") }
    }
}
