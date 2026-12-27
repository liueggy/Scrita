import SwiftUI
import ScritaCore

struct ExportSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let project: WidgetProject
    @State private var shareURL: URL?
    @State private var toastMessage: String?

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }
    private var filename: String {
        ScriptableURLBuilder.sanitizedFilename(from: project.name, mode: store.settings.exportFilenameMode)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(filename)
                                .font(.subheadline.monospaced().weight(.medium))
                            Text("v\(project.currentVersion)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(ScriptableExporter.shared.isScriptableInstalled ? "已安装" : "未检测")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(ScriptableExporter.shared.isScriptableInstalled ? Color.green : Color.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background((ScriptableExporter.shared.isScriptableInstalled ? Color.green : Color.gray).opacity(0.14), in: Capsule())
                    }
                }

                Section {
                    Button {
                        ScriptableExporter.shared.copyAndOpenNew(code: project.code, projectName: project.name)
                        dismiss()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.up.right")
                            Text("复制代码并打开 Scriptable")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity, minHeight: 22, alignment: .center)
                    }
                    .scritaPrimaryButton(tint: accent)
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                } footer: {
                    Text("跳转后在新建脚本中粘贴，点击右下角 ▶ 即可交互预览与添加桌面组件。")
                }

                Section {
                    Button {
                        if let url = try? ScriptableExporter.shared.makeTemporaryJSFile(
                            code: project.code,
                            projectName: project.name,
                            filenameMode: store.settings.exportFilenameMode
                        ) {
                            shareURL = url
                        }
                    } label: {
                        Label("导出 .js 文件（通过分享导入 Scriptable）", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        ScriptableExporter.shared.openExistingInScriptable(
                            projectName: project.name,
                            mode: store.settings.jumpMode,
                            filenameMode: store.settings.exportFilenameMode
                        )
                        dismiss()
                    } label: {
                        Label("在 Scriptable 中运行同名脚本", systemImage: "play.circle")
                    }

                    Button {
                        ScriptableExporter.shared.copyToClipboard(project.code)
                        toastMessage = "已复制脚本代码"
                    } label: {
                        Label("仅复制代码", systemImage: "doc.on.doc")
                    }
                }

                if let toastMessage {
                    Section {
                        Text(toastMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("导出至 Scriptable")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .sheet(item: Binding(
                get: { shareURL.map { ShareFileItem(url: $0) } },
                set: { if $0 == nil { shareURL = nil } }
            )) { item in
                ActivityView(items: [item.url])
            }
        }
        .presentationDetents([.medium])
    }
}

struct ShareFileItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
