import SwiftUI
import UniformTypeIdentifiers
import ScritaCore

struct SettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    private let logger = AppLogger.shared

    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    var body: some View {
        NavigationStack {
            Form {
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
                            Text(ScritaBuild.displayVersion)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 2)
                }

                Section("AI") {
                    NavigationLink {
                        ProvidersSettingsView()
                    } label: {
                        HStack {
                            Label("AI 服务商", systemImage: "cpu")
                            Spacer()
                            Text(store.activeProviderAndModel?.model.label ?? "未选择")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    NavigationLink {
                        GenerationSettingsView()
                    } label: {
                        Label("生成与提示词", systemImage: "sparkles")
                    }
                }

                Section("工作区") {
                    NavigationLink {
                        AppearanceSettingsView()
                    } label: {
                        HStack {
                            Label("外观与主题", systemImage: "paintpalette")
                            Spacer()
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(accent)
                                    .frame(width: 12, height: 12)
                                Text(store.settings.accentDisplayName)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    NavigationLink {
                        EditorPreviewSettingsView()
                    } label: {
                        Label("编辑器与预览", systemImage: "curlybraces")
                    }

                    NavigationLink {
                        ScriptableSettingsView()
                    } label: {
                        Label("Scriptable 导出", systemImage: "arrow.up.right.square")
                    }
                }

                Section("诊断与数据") {
                    NavigationLink {
                        AppLogsView()
                    } label: {
                        HStack {
                            Label("运行与网络日志", systemImage: "doc.text.magnifyingglass")
                            Spacer()
                            if logger.errorCount > 0 {
                                Text("\(logger.errorCount) 错误")
                                    .font(.caption.monospaced().weight(.semibold))
                                    .foregroundStyle(.red)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.red.opacity(0.12), in: Capsule())
                            } else {
                                Text("\(logger.entries.count)")
                                    .font(.subheadline.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    NavigationLink {
                        StorageSettingsView()
                    } label: {
                        HStack {
                            Label("备份与缓存", systemImage: "externaldrive")
                            Spacer()
                            Text(store.cacheSizeLabel)
                                .font(.subheadline.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ScritaTheme.canvasBackground(isDark: isDark))
            .navigationTitle("设置")
        }
        .tint(accent)
    }
}

struct AppearanceSettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        Form {
            Section("主题色") {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("当前配色")
                        Spacer()
                        Text(store.settings.accentDisplayName)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 12) {
                        ForEach(AccentPreset.all) { preset in
                            let swatch = Color(hex: preset.hex(isDark: isDark))
                            let active = store.settings.accentPresetId == preset.id
                            Button {
                                store.settings.accentPresetId = preset.id
                                store.persist()
                            } label: {
                                Circle()
                                    .fill(swatch)
                                    .frame(width: 28, height: 28)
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
                            .frame(width: 28, height: 28)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("外观模式") {
                Picker("模式", selection: Binding(
                    get: { store.settings.appearance },
                    set: { store.settings.appearance = $0; store.persist() }
                )) {
                    ForEach(AppearancePreference.allCases) { opt in
                        Text(opt.label).tag(opt)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
        .scrollContentBackground(.hidden)
        .background(ScritaTheme.canvasBackground(isDark: isDark))
        .navigationTitle("外观与主题")
        .navigationBarTitleDisplayMode(.inline)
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

struct GenerationSettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(
                    get: { store.settings.tokenSaverMode },
                    set: { store.settings.tokenSaverMode = $0; store.persist() }
                )) {
                    Label("省 Token 模式", systemImage: "leaf")
                }

                Picker(selection: Binding(
                    get: { store.settings.reasoningEffort },
                    set: { store.settings.reasoningEffort = $0; store.persist() }
                )) {
                    ForEach(ReasoningEffort.allCases) { level in
                        Text(level.label).tag(level)
                    }
                } label: {
                    Label("思考程度", systemImage: "brain")
                }

                Toggle(isOn: Binding(
                    get: { store.settings.autoExpandReasoning },
                    set: { store.settings.autoExpandReasoning = $0; store.persist() }
                )) {
                    Label("默认展开思考过程", systemImage: "text.magnifyingglass")
                }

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
            } header: {
                Text("参数")
            } footer: {
                Text("开启省 Token 模式后会压缩共享 kit、裁剪旧对话历史并优先使用补丁更新代码。")
            }

            Section {
                TextEditor(text: Binding(
                    get: { store.settings.systemPromptExtra },
                    set: { store.settings.systemPromptExtra = $0; store.persist() }
                ))
                .frame(minHeight: 140)

                if store.settings.systemPromptExtra != AppSettings().systemPromptExtra {
                    Button("恢复默认提示词") {
                        store.settings.systemPromptExtra = AppSettings().systemPromptExtra
                        store.persist()
                    }
                }
            } header: {
                Text("附加系统提示词")
            }
        }
        .scrollContentBackground(.hidden)
        .background(ScritaTheme.canvasBackground(isDark: isDark))
        .navigationTitle("生成与提示词")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct EditorPreviewSettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Form {
            Section("代码编辑器") {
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
            }

            Section("预览与运行") {
                Picker(selection: Binding(
                    get: { store.settings.defaultPreviewFamily },
                    set: { store.settings.defaultPreviewFamily = $0; store.persist() }
                )) {
                    ForEach(WidgetFamily.allCases) { f in
                        Text(f.isLockScreen ? f.displayName : f.shortLabel).tag(f)
                    }
                } label: {
                    Label("默认尺寸", systemImage: "rectangle.grid.1x2")
                }

                Toggle(isOn: Binding(
                    get: { store.settings.allowLiveNetwork },
                    set: { store.settings.allowLiveNetwork = $0; store.persist() }
                )) {
                    Label("允许手动预览联网", systemImage: "globe")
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

                Toggle(isOn: Binding(
                    get: { store.settings.autoPreviewOnEdit },
                    set: { store.settings.autoPreviewOnEdit = $0; store.persist() }
                )) {
                    Label("编辑时自动离线预览", systemImage: "bolt.circle")
                }

                Toggle(isOn: Binding(
                    get: { store.settings.enableHaptics },
                    set: { store.settings.enableHaptics = $0; store.persist() }
                )) {
                    Label("触感反馈", systemImage: "hand.tap")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(ScritaTheme.canvasBackground(isDark: colorScheme == .dark))
        .navigationTitle("编辑器与预览")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ScriptableSettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Form {
            Section {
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
            } footer: {
                Text("导出时会自动复制脚本并打开 Scriptable，或通过系统分享将 .js 文件直接导入 Scriptable。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(ScritaTheme.canvasBackground(isDark: colorScheme == .dark))
        .navigationTitle("Scriptable 导出")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct StorageSettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @State private var shareBackupURL: URL?
    @State private var showBackupImporter = false
    @State private var statusNotice: String?

    var body: some View {
        Form {
            Section("项目备份") {
                Button {
                    shareBackupURL = store.exportAllBackupJSON()
                } label: {
                    HStack {
                        Label("导出备份 JSON", systemImage: "arrow.down.doc")
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }

                Button {
                    showBackupImporter = true
                } label: {
                    HStack {
                        Label("导入备份 JSON", systemImage: "arrow.up.doc")
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }

                Button {
                    let added = store.restoreStarterTemplates()
                    statusNotice = added > 0 ? "已恢复 \(added) 个内置示例组件" : "内置示例组件均已存在"
                    ScritaHaptics.light(enabled: store.settings.enableHaptics)
                } label: {
                    HStack {
                        Label("恢复内置示例组件", systemImage: "arrow.counterclockwise")
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                }
            }

            Section("缓存") {
                Button {
                    store.clearCache()
                    statusNotice = "已清理应用与缩略图缓存"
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
        .scrollContentBackground(.hidden)
        .background(ScritaTheme.canvasBackground(isDark: colorScheme == .dark))
        .navigationTitle("备份与缓存")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: Binding(
            get: { shareBackupURL.map { ShareFileItem(url: $0) } },
            set: { if $0 == nil { shareBackupURL = nil } }
        )) { item in
            ActivityView(items: [item.url])
        }
        .fileImporter(
            isPresented: $showBackupImporter,
            allowedContentTypes: [UTType.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                do {
                    let count = try store.importBackupJSON(from: url)
                    statusNotice = "已成功导入 \(count) 个组件"
                    ScritaHaptics.success(enabled: store.settings.enableHaptics)
                } catch {
                    statusNotice = "导入失败：\(error.localizedDescription)"
                }
            case .failure(let error):
                statusNotice = "导入失败：\(error.localizedDescription)"
            }
        }
        .alert("提示", isPresented: Binding(get: { statusNotice != nil }, set: { if !$0 { statusNotice = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(statusNotice ?? "")
        }
    }
}
