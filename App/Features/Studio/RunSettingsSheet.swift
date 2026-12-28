import SwiftUI
import ScritaCore

struct RunSettingsSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Bindable var vm: StudioViewModel
    @State private var confirmReset = false

    var body: some View {
        @Bindable var session = vm.preview
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $session.networkEnabled) {
                        Label("实时网络", systemImage: "network")
                    }
                    .accessibilityIdentifier("studio.network")
                    .disabled(!store.settings.allowLiveNetwork || session.isRunning)
                    Toggle(isOn: $session.dialogsEnabled) {
                        Label("脚本表单与网页", systemImage: "rectangle.and.pencil.and.ellipsis")
                    }
                    .disabled(session.isRunning)
                    Toggle(isOn: $session.actionsEnabled) {
                        Label("组件点击与开关", systemImage: "hand.tap")
                    }
                } header: {
                    Text("本次工作室会话")
                } footer: {
                    Text(store.settings.allowLiveNetwork
                         ? "应用运行会进入脚本的 runsInApp 分支。刷新组件会执行 runsInWidget。仅手动运行与点击允许联网，请先核对脚本。"
                         : "全局实时网络已关闭。可在设置的编辑器与预览页面开启。")
                }

                Section("默认设置") {
                    NavigationLink("系统接口") { SystemAccessView() }
                    NavigationLink("功能开关") { FeatureDefaultsView() }
                }
                Section("预览偏好") {
                    Toggle("编辑时自动离线预览", isOn: Binding(
                        get: { store.settings.autoPreviewOnEdit },
                        set: { store.settings.autoPreviewOnEdit = $0; store.persist() }
                    ))
                    Picker("请求与等待超时", selection: Binding(
                        get: { store.settings.scriptTimeoutSeconds },
                        set: { store.settings.scriptTimeoutSeconds = $0; store.persist() }
                    )) {
                        ForEach([5, 10, 30], id: \.self) { Text("\($0) 秒").tag($0) }
                    }
                }
                Section {
                    Button("清除登录与沙盒", role: .destructive) { confirmReset = true }
                } footer: {
                    Text("网页和 Request 分别使用临时 Cookie。更换代码、离开工作室或清除会话将移除 Cookie、虚拟 Keychain 和文件。不会注销服务器上的账号。")
                }
            }
            .navigationTitle("运行设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .confirmationDialog("清除当前会话的登录、文件和开关状态？", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("清除并离线预览", role: .destructive) { vm.resetSandbox() }
                Button("取消", role: .cancel) {}
            }
        }
        .presentationDetents([.large])
    }
}

struct RequestHistoryView: View {
    let requests: [PreviewTrace]

    var body: some View {
        if requests.isEmpty {
            ContentUnavailableView("本次没有请求", systemImage: "network",
                                   description: Text("使用 Request 加载数据或图片后，在这里查看状态与耗时。"))
        } else {
            List {
                Section {
                    ForEach(requests) { request in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(request.method).font(.caption.bold())
                                Text(verbatim: request.host).font(.callout.monospaced()).lineLimit(1)
                                Spacer()
                                if request.status > 0 {
                                    Text("\(request.status)")
                                        .font(.caption.monospacedDigit().bold())
                                        .foregroundStyle((200..<400).contains(request.status) ? Color.green : .orange)
                                }
                            }
                            if let error = request.error { Text(error).font(.caption).foregroundStyle(.orange) }
                            Text("\(request.milliseconds) ms · \(request.bytes) B")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("仅展示本次脚本的请求摘要，隐藏路径、查询参数、请求头和正文。")
                }
            }
            .listStyle(.insetGrouped)
        }
    }
}
