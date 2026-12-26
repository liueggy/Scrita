import SwiftUI
import UniformTypeIdentifiers
import ScritaCore

struct SettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var showAddProvider = false
    @State private var editingProvider: AIProvider?
    @State private var showFolderPicker = false
    @State private var showSystemPromptSheet = false
    @State private var shareBackupURL: URL?

    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    var body: some View {
        @Bindable var store = store

        NavigationStack {
            Form {
                // Brand row
                Section {
                    HStack(spacing: 12) {
                        Image("ScritaLogo")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 48, height: 48)
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Scrita")
                                .font(.headline)
                            Text("1.0.0")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 2)
                }

                // Appearance (no in-app glass toggle!)
                Section("外观") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("主题色", systemImage: "paintpalette")
                            Spacer()
                            Text(store.settings.accentDisplayName)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        HStack(spacing: 10) {
                            ForEach(AccentPreset.all) { preset in
                                let swatch = Color(hex: preset.hex(isDark: isDark))
                                let active = store.settings.accentPresetId == preset.id
                                Button {
                                    store.settings.accentPresetId = preset.id
                                    store.persist()
                                } label: {
                                    Circle()
                                        .fill(swatch)
                                        .frame(width: 26, height: 26)
                                        .overlay {
                                            if active {
                                                Circle()
                                                    .strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 2)
                                                    .padding(2)
                                            }
                                        }
                                        .overlay {
                                            if active {
                                                Circle().strokeBorder(swatch, lineWidth: 1.5)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(preset.name)
                            }
                            ColorPicker("", selection: customColorBinding, supportsOpacity: false)
                                .labelsHidden()
                                .frame(width: 26, height: 26)
                        }
                    }
                    .padding(.vertical, 4)

                    Picker(selection: Binding(
                        get: { store.settings.appearance },
                        set: { store.settings.appearance = $0; store.persist() }
                    )) {
                        ForEach(AppearancePreference.allCases) { opt in
                            Text(opt.label).tag(opt)
                        }
                    } label: {
                        Label("模式", systemImage: "circle.lefthalf.filled")
                    }

                    HStack {
                        Label("界面材质", systemImage: "square.3.layers.3d")
                        Spacer()
                        Text(ScritaSystemMaterial.currentLabel)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                // AI Providers
                Section {
                    ForEach(store.providers) { provider in
                        Button {
                            editingProvider = provider
                        } label: {
                            HStack {
                                Label {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(provider.name)
                                            .foregroundStyle(.primary)
                                        Text(provider.hostLabel)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                } icon: {
                                    Image(systemName: "cpu")
                                }
                                Spacer()
                                Text("\(provider.visibleModels.count) 可见")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    HStack {
                        Text("AI 服务商")
                        Spacer()
                        Button {
                            showAddProvider = true
                        } label: {
                            Label("添加", systemImage: "plus")
                                .font(.caption.weight(.semibold))
                        }
                        .textCase(nil)
                    }
                }

                // Generation
                Section("生成") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("Temperature", systemImage: "slider.horizontal.3")
                            Spacer()
                            Text(String(format: "%.1f", store.settings.temperature))
                                .font(.subheadline.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: Binding(
                            get: { store.settings.temperature },
                            set: { store.settings.temperature = $0; store.persist() }
                        ), in: 0...1.5, step: 0.1)
                    }

                    Toggle(isOn: Binding(
                        get: { store.settings.streamSSE },
                        set: { store.settings.streamSSE = $0; store.persist() }
                    )) {
                        Label("流式输出", systemImage: "bolt")
                    }

                    Toggle(isOn: Binding(
                        get: { store.settings.autoAttachLogsOnFix },
                        set: { store.settings.autoAttachLogsOnFix = $0; store.persist() }
                    )) {
                        Label("修复附带日志", systemImage: "exclamationmark.triangle")
                    }

                    Button {
                        showSystemPromptSheet = true
                    } label: {
                        HStack {
                            Label("系统提示词", systemImage: "doc.text")
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }

                // Editor & Preview
                Section("编辑器与预览") {
                    Picker(selection: Binding(
                        get: { store.settings.editorFontSize },
                        set: { store.settings.editorFontSize = $0; store.persist() }
                    )) {
                        ForEach([12, 13, 14, 15, 16], id: \.self) { sz in
                            Text("\(sz)pt").tag(sz)
                        }
                    } label: {
                        Label("字号", systemImage: "textformat.size")
                    }

                    Toggle(isOn: Binding(
                        get: { store.settings.editorWordWrap },
                        set: { store.settings.editorWordWrap = $0; store.persist() }
                    )) {
                        Label("自动换行", systemImage: "text.word.spacing")
                    }

                    Toggle(isOn: Binding(
                        get: { store.settings.highContrastCode },
                        set: { store.settings.highContrastCode = $0; store.persist() }
                    )) {
                        Label("高对比代码", systemImage: "circle.righthalf.filled")
                    }

                    Picker(selection: Binding(
                        get: { store.settings.defaultPreviewFamily },
                        set: { store.settings.defaultPreviewFamily = $0; store.persist() }
                    )) {
                        ForEach(WidgetFamily.primaryStageChoices) { f in
                            Text(f == .accessoryRectangular ? "锁屏" : f.shortLabel).tag(f)
                        }
                    } label: {
                        Label("默认尺寸", systemImage: "rectangle.grid.1x2")
                    }

                    Toggle(isOn: Binding(
                        get: { store.settings.allowLiveNetwork },
                        set: { store.settings.allowLiveNetwork = $0; store.persist() }
                    )) {
                        Label("实时网络", systemImage: "globe")
                    }

                    Picker(selection: Binding(
                        get: { store.settings.scriptTimeoutSeconds },
                        set: { store.settings.scriptTimeoutSeconds = $0; store.persist() }
                    )) {
                        ForEach([5, 10, 30], id: \.self) { sec in
                            Text("\(sec)s").tag(sec)
                        }
                    } label: {
                        Label("超时", systemImage: "clock")
                    }

                    Toggle(isOn: Binding(
                        get: { store.settings.autoSnapshot },
                        set: { store.settings.autoSnapshot = $0; store.persist() }
                    )) {
                        Label("自动快照", systemImage: "clock.arrow.circlepath")
                    }
                }

                // Scriptable
                Section("Scriptable") {
                    Toggle(isOn: Binding(
                        get: { store.isScriptableFolderBound },
                        set: { enable in
                            if enable {
                                showFolderPicker = true
                            } else {
                                ScriptableExporter.shared.clearFolderBookmark()
                                store.refreshFolderBindingState()
                            }
                        }
                    )) {
                        Label("iCloud 目录", systemImage: "folder")
                    }

                    Picker(selection: Binding(
                        get: { store.settings.jumpMode },
                        set: { store.settings.jumpMode = $0; store.persist() }
                    )) {
                        ForEach(ScriptableJumpMode.allCases) { m in
                            Text(m.label).tag(m)
                        }
                    } label: {
                        Label("默认跳转", systemImage: "arrow.up.right")
                    }

                    Picker(selection: Binding(
                        get: { store.settings.exportFilenameMode },
                        set: { store.settings.exportFilenameMode = $0; store.persist() }
                    )) {
                        ForEach(ExportFilenameMode.allCases) { m in
                            Text(m.label).tag(m)
                        }
                    } label: {
                        Label("文件名", systemImage: "doc.badge.gearshape")
                    }
                }

                // Storage
                Section("存储") {
                    Button {
                        shareBackupURL = store.exportAllBackupJSON()
                    } label: {
                        HStack {
                            Label("导出备份", systemImage: "arrow.down.doc")
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }

                    Button {
                        store.clearCache()
                    } label: {
                        HStack {
                            Label("清理缓存", systemImage: "trash")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(store.cacheSizeLabel)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("设置")
            .sheet(isPresented: $showAddProvider) {
                AddProviderSheet()
            }
            .sheet(item: $editingProvider) { provider in
                ProviderDetailSheet(provider: provider)
            }
            .sheet(isPresented: $showSystemPromptSheet) {
                NavigationStack {
                    Form {
                        TextEditor(text: Binding(
                            get: { store.settings.systemPromptExtra },
                            set: { store.settings.systemPromptExtra = $0; store.persist() }
                        ))
                        .frame(minHeight: 160)
                    }
                    .navigationTitle("系统提示词")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("完成") { showSystemPromptSheet = false }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
            .fileImporter(isPresented: $showFolderPicker, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
                if case .success(let urls) = result, let folder = urls.first {
                    try? ScriptableExporter.shared.saveFolderBookmark(for: folder)
                }
                store.refreshFolderBindingState()
            }
            .sheet(item: Binding(
                get: { shareBackupURL.map { ShareFileItem(url: $0) } },
                set: { if $0 == nil { shareBackupURL = nil } }
            )) { item in
                ActivityView(items: [item.url])
            }
        }
        .tint(accent)
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: { Color(hex: store.settings.customAccentHex) },
            set: { newColor in
                store.settings.accentPresetId = "custom"
                store.settings.customAccentHex = newColor.hexString
                store.persist()
            }
        )
    }
}
