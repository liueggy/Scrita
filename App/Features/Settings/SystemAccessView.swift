import SwiftUI
import ScritaCore
import UIKit

struct SystemAccessView: View {
    @Environment(ScritaStore.self) private var store
    @State private var demo: WidgetProject?
    @State private var notice: String?
    @State private var pending = 0
    @State private var confirmCancel = false

    private func allowed(_ item: SystemCapability) -> Binding<Bool> {
        Binding(get: { store.settings.studio.system.contains(item) }, set: { enabled in
            if enabled { store.settings.studio.system.insert(item) }
            else { store.settings.studio.system.remove(item) }
            store.persist()
        })
    }

    var body: some View {
        List {
            Section {
                Text("自动预览使用示例数据。开启接口后，点「试运行」再点「应用运行」。除设备状态外，每次调用都需要你的确认。")
                    .font(.subheadline).foregroundStyle(.secondary)
                if !store.settings.studio.dialogs {
                    Text("默认脚本表单已关闭，请在功能开关中开启后再试。").font(.footnote).foregroundStyle(.orange)
                }
            } footer: {
                Text("读取日历、提醒、位置或剪贴板时必须关闭实时网络。iOS 还会单独询问系统权限。")
            }
            Section("允许脚本请求") {
                ForEach(SystemCapability.allCases) { item in
                    VStack(alignment: .leading, spacing: 7) {
                        Toggle(isOn: allowed(item)) {
                            Label(item.title, systemImage: item.symbol)
                        }
                        .accessibilityIdentifier("system.toggle." + item.id)
                        Text(item.detail).font(.caption).foregroundStyle(.secondary)
                        if item == .haptics && !store.settings.enableHaptics {
                            Text("应用的触感反馈已在编辑器与预览中关闭。").font(.caption).foregroundStyle(.orange)
                        }
                        HStack(spacing: 8) {
                            Text(item.api).font(.caption.monospaced()).lineLimit(2)
                            Spacer(minLength: 0)
                            Button {
                                demo = WidgetProject(name: item.title + "示例", category: "工具", code: item.example)
                            } label: {
                                Label("试运行", systemImage: "play.fill").font(.caption.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .fixedSize()
                            .accessibilityIdentifier("system.demo." + item.id)
                        }
                    }
                    .padding(.vertical, 6)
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
