import SwiftUI
import ScritaCore

struct ExportSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let project: WidgetProject
    var onApplyFix: ((String) -> Void)? = nil
    var onExportPoster: (() -> Void)? = nil

    @State private var shareURL: URL?
    @State private var toastMessage: String?

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }
    private var filename: String {
        ScriptableURLBuilder.sanitizedFilename(from: project.name, mode: store.settings.exportFilenameMode)
    }
    private var diagnostics: [ScriptableDiagnostic] {
        ScriptableLinter.analyze(code: project.code)
    }
    private var issueDiagnostics: [ScriptableDiagnostic] {
        diagnostics.filter { $0.severity == .error || $0.severity == .warning }
    }
    private var canAutoWrapPreview: Bool {
        diagnostics.contains(where: { $0.id == "no-inapp-preview" })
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

                // Preflight check badge
                Section("导出前预检") {
                    if issueDiagnostics.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                            Text("已通过 Scriptable 兼容与预览检测")
                                .font(.subheadline)
                        }
                    } else {
                        ForEach(issueDiagnostics.prefix(3)) { diag in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: diag.severity == .error ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                                    .foregroundStyle(diag.severity == .error ? Color.red : Color.orange)
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(diag.title)
                                        .font(.caption.weight(.semibold))
                                    Text(diag.suggestion)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }

                        if canAutoWrapPreview {
                            Button {
                                let fixed = ScriptableLinter.applyAllSafeFixes(code: project.code)
                                onApplyFix?(fixed)
                                toastMessage = "已自动补全预览分支、Retina 与 Script.complete()"
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "wand.and.stars")
                                    Text("一键修复兼容建议 · 0 Token")
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundStyle(ScritaTheme.inkPrimary(isDark: colorScheme == .dark))
                                .frame(maxWidth: .infinity, minHeight: 34, alignment: .center)
                                .background(ScritaTheme.subtleFill(isDark: colorScheme == .dark), in: Capsule())
                            }
                            .buttonStyle(.scritaPressable)
                        }
                    }
                }

                Section("Scrita 桌面组件") {
                    let groupStatus = WidgetBridgeService.shared.status()
                    HStack(spacing: 8) {
                        Image(systemName: groupStatus.isConnected ? "checkmark.circle.fill" : "info.circle")
                            .foregroundStyle(groupStatus.isConnected ? Color.green : Color.orange)
                        Text(groupStatus.isConnected ? "App Group 已连通 · 可直接添加到桌面" : "未检测到 App Group · 桌面仅运行内置模板")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        WidgetBridgeService.shared.syncCatalog(
                            projects: store.projects,
                            allowLiveNetwork: store.settings.allowLiveNetwork
                        )
                        toastMessage = groupStatus.isConnected
                            ? "已同步至桌面并刷新组件"
                            : "已刷新桌面组件（当前仅内置模板可用）"
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "apps.iphone")
                            Text("同步并刷新桌面组件")
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity, minHeight: 28, alignment: .center)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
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
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .center)
                        .background(accent, in: Capsule())
                    }
                    .buttonStyle(.scritaPressable)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowBackground(Color.clear)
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

                    if let onExportPoster {
                        Button {
                            dismiss()
                            onExportPoster()
                        } label: {
                            Label("分享高清预览海报 PNG", systemImage: "photo")
                        }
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
            .scrollContentBackground(.hidden)
            .background(ScritaTheme.canvasBackground(isDark: colorScheme == .dark))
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
        .presentationDetents([.medium, .large])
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
