import SwiftUI
import UniformTypeIdentifiers
import ScritaCore

struct ExportSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let project: WidgetProject
    @State private var jumpMode: ScriptableJumpMode = .open
    @State private var showFolderPicker = false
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
                    if store.isScriptableFolderBound {
                        Picker("跳转", selection: $jumpMode) {
                            ForEach(ScriptableJumpMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        Button {
                            do {
                                _ = try ScriptableExporter.shared.writeAndOpen(
                                    code: project.code,
                                    projectName: project.name,
                                    mode: jumpMode,
                                    filenameMode: store.settings.exportFilenameMode
                                )
                                dismiss()
                            } catch {
                                toastMessage = error.localizedDescription
                            }
                        } label: {
                            Label("写入并打开 Scriptable", systemImage: "arrow.up.right")
                                .frame(maxWidth: .infinity)
                        }
                        .scritaPrimaryButton(tint: accent)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    } else {
                        Button {
                            _ = try? ScriptableExporter.shared.writeAndOpen(
                                code: project.code,
                                projectName: project.name,
                                mode: .add,
                                filenameMode: store.settings.exportFilenameMode
                            )
                            dismiss()
                        } label: {
                            Label("复制并打开新建", systemImage: "arrow.up.right")
                                .frame(maxWidth: .infinity)
                        }
                        .scritaPrimaryButton(tint: accent)

                        Button {
                            showFolderPicker = true
                        } label: {
                            Label("授权 iCloud Scriptable 目录", systemImage: "folder.badge.plus")
                        }
                    }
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
                        Label("分享 .js 文件", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        ScriptableExporter.shared.copyToClipboard(project.code)
                        toastMessage = "已复制"
                    } label: {
                        Label("复制代码", systemImage: "doc.on.doc")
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
            .onAppear {
                jumpMode = store.settings.jumpMode
            }
            .fileImporter(
                isPresented: $showFolderPicker,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let folder = urls.first {
                    do {
                        try ScriptableExporter.shared.saveFolderBookmark(for: folder)
                        store.refreshFolderBindingState()
                        toastMessage = "已授权目录"
                    } catch {
                        toastMessage = error.localizedDescription
                    }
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
