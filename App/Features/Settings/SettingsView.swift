import SwiftUI
import UniformTypeIdentifiers
import ScritaCore

/// The same settings tree is embedded in the editor so opening it never
/// discards code, conversations, temporary credentials or the user's scroll.
struct SettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    var presented = false
    @State private var query = ""
    private let logger = AppLogger.shared

    private enum Destination: String, Identifiable, CaseIterable {
        case account = "ChatGPT"
        case providers = "AI 服务商"
        case generation = "生成与提示词"
        case knowledge = "Skills 与知识库"
        case defaults = "功能开关"
        case system = "系统接口"
        case homeWidget = "桌面组件"
        case editor = "编辑器与预览"
        case appearance = "外观与主题"
        case export = "Scriptable 导出"
        case diagnostics = "运行与网络日志"
        case storage = "备份与缓存"

        var id: String { rawValue }
        var section: String {
            switch self {
            case .account, .providers, .generation, .knowledge: return "账户与模型"
            case .defaults, .system, .homeWidget, .editor, .appearance, .export: return "工作区"
            case .diagnostics, .storage: return "诊断与数据"
            }
        }
        var icon: String {
            switch self {
            case .account: return "person.crop.circle"
            case .providers: return "cpu"
            case .generation: return "sparkles"
            case .knowledge: return "books.vertical"
            case .defaults: return "switch.2"
            case .system: return "iphone.gen3"
            case .homeWidget: return "apps.iphone"
            case .editor: return "curlybraces"
            case .appearance: return "paintpalette"
            case .export: return "arrow.up.right.square"
            case .diagnostics: return "doc.text.magnifyingglass"
            case .storage: return "externaldrive"
            }
        }
        var keywords: String {
            switch self {
            case .account: return "登录 认证 账号 OpenAI 用量 订阅 授权 注销"
            case .providers: return "API Key 密钥 模型 选择 地址 测试"
            case .generation: return "温度 思考 推理 流式 省 Token 系统提示词"
            case .knowledge: return "Skills 技能 RAG 知识库 文档 规范 提示词"
            case .defaults: return "进入动画 动效 排布 紧凑列表 交互 表单 网页 AI 工具 函数调用 摘要 隐私 离线语音输入 长按 麦克风 录音 听写 TinyASR 简体 繁体"
            case .system: return "权限 通知 剪贴板 位置 定位 日历 设备 电量 提醒 触感 脚本 示例"
            case .homeWidget: return "桌面 锁屏 小组件 WidgetKit App Group 证书 同步 刷新"
            case .editor: return "字号 换行 代码 对比度 默认尺寸 锁屏 网络 联网 超时 快照 触感 自动离线预览"
            case .appearance: return "配色 颜色 浅色 深色 跟随系统 图标 AppIcon 珍珠 晨曦 暮色 潮汐"
            case .export: return "跳转 文件名 复制 分享 脚本"
            case .diagnostics: return "错误 报错 请求 诊断 调试"
            case .storage: return "空间 数据 导入 清除 恢复 迁移 JSON"
            }
        }
    }

    private var filtered: [Destination] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return Destination.allCases.filter {
            term.isEmpty || ($0.rawValue + " " + $0.keywords).localizedCaseInsensitiveContains(term)
        }
    }

    @ViewBuilder
    private func destination(_ entry: Destination) -> some View {
        switch entry {
        case .account: ChatGPTAccountsView()
        case .providers: ProvidersSettingsView()
        case .generation: GenerationSettingsView()
        case .knowledge: KnowledgeSkillsView()
        case .defaults: FeatureDefaultsView()
        case .system: SystemAccessView()
        case .homeWidget: HomeWidgetSettingsView()
        case .editor: EditorPreviewSettingsView()
        case .appearance: AppearanceSettingsView()
        case .export: ScriptableSettingsView()
        case .diagnostics: AppLogsView()
        case .storage: StorageSettingsView()
        }
    }

    private func summary(_ entry: Destination) -> String {
        switch entry {
        case .account: return store.chatGPT.connectionLabel
        case .providers: return store.activeProviderAndModel?.model.label ?? "未选择"
        case .generation: return store.settings.reasoningEffort.label
        case .knowledge:
            let count = store.settings.knowledgeItems.filter(\.isEnabled).count
            return count > 0 ? "\(count) 启用" : "\(store.settings.knowledgeItems.count)"
        case .system: return "\(store.settings.studio.system.count) / \(SystemCapability.allCases.count)"
        case .homeWidget: return WidgetBridgeService.shared.status().isConnected ? "已同步 \(store.projects.count)" : "内置模式"
        case .appearance: return store.settings.accentDisplayName
        case .diagnostics: return logger.errorCount > 0 ? "\(logger.errorCount) 个错误" : "\(logger.entries.count)"
        case .storage: return store.cacheSizeLabel
        default: return ""
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScritaSearchBar(text: $query, prompt: "查找设置、权限或功能", id: "settings.search")
                    .padding(.horizontal, 16).padding(.top, 6)
                if filtered.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    List {
                        let accent = store.accentColor(isDark: colorScheme == .dark)
                        ForEach(["账户与模型", "工作区", "诊断与数据"], id: \.self) { section in
                            let entries = filtered.filter { $0.section == section }
                            if !entries.isEmpty {
                                Section(section) {
                                    ForEach(entries) { item in
                                        NavigationLink {
                                            destination(item)
                                        } label: {
                                            HStack(spacing: 12) {
                                                ScritaIconBadge(symbol: item.icon, tint: accent, size: 28)
                                                Text(item.rawValue)
                                                    .font(.body)
                                                    .layoutPriority(1)
                                                Spacer(minLength: 4)
                                                let badge = summary(item)
                                                if !badge.isEmpty {
                                                    Text(badge)
                                                        .font(.subheadline)
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(1)
                                                }
                                            }
                                            .frame(minHeight: 34)
                                        }
                                        .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] }
                                        .accessibilityIdentifier("settings." + item.id)
                                    }
                                }
                            }
                        }
                        if query.isEmpty {
                            Section {
                                HStack(spacing: 12) {
                                    Image("ScritaLogo")
                                        .resizable()
                                        .frame(width: 36, height: 36)
                                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .strokeBorder(ScritaTheme.border(isDark: colorScheme == .dark), lineWidth: 0.6)
                                        )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Scrita")
                                            .font(.subheadline.weight(.semibold))
                                        Text("Scriptable Widget Studio")
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(ScritaBuild.displayVersion)
                                        .font(.caption.monospaced().weight(.medium))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(ScritaTheme.subtleFill(isDark: colorScheme == .dark), in: Capsule())
                                }
                                .padding(.vertical, 2)
                                .listRowBackground(Color.clear)
                            }
                        }
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .scrollContentBackground(.hidden)
                }
            }
            .scritaEntrance()
            .background(ScritaTheme.canvasBackground(isDark: colorScheme == .dark))
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if presented {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { dismiss() }.accessibilityIdentifier("settings.done")
                    }
                }
            }
        }
        .tint(store.accentColor(isDark: colorScheme == .dark))
    }
}

struct FeatureDefaultsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func binding(_ property: WritableKeyPath<StudioPreferences, Bool>) -> Binding<Bool> {
        Binding(get: { store.settings.studio[keyPath: property] }, set: {
            store.settings.studio[keyPath: property] = $0
            store.persistLocalSettings()
        })
    }

    var body: some View {
        Form {
            Section {
                Toggle("进入动画", isOn: binding(\.animatedEntrance))
                    .accessibilityIdentifier("features.motion")
                Toggle("组件页使用紧凑列表", isOn: binding(\.compactLibrary))
                    .accessibilityIdentifier("features.compact")
            } header: { Text("界面") } footer: {
                if reduceMotion { Text("当前已按系统的「减弱动态效果」暂停进入动画。") }
            }
            Section {
                Toggle("组件点击与开关", isOn: binding(\.interactions))
                Toggle("脚本表单与网页", isOn: binding(\.dialogs))
                Toggle("允许共享检查摘要", isOn: binding(\.shareSummary))
                Toggle("启用模型函数调用", isOn: binding(\.functionCalling))
            } header: { Text("新会话默认值") } footer: {
                Text("新打开的工作室使用这些设置，当前会话可独立调整。摘要不包含凭据或原始日志。函数调用查阅资料可能增加一次模型请求。实时网络每次都从关闭开始。")
            }
            VoiceInputSettings()
            Section {
                NavigationLink("系统接口授权与示例") { SystemAccessView() }
                NavigationLink("网络、自动预览与快照") { EditorPreviewSettingsView() }
            }
        }
        .scrollContentBackground(.hidden)
        .background(ScritaTheme.canvasBackground(isDark: colorScheme == .dark))
        .navigationTitle("功能开关")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AppearanceSettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    @State private var currentIconName: String? = UIApplication.shared.alternateIconName
    @State private var iconErrorMessage: String?

    private struct AppIconOption: Identifiable {
        let id: String
        let alternateName: String?
        let title: String
        let previewAsset: String

        static let all: [AppIconOption] = [
            AppIconOption(id: "pearl", alternateName: nil, title: "珍珠", previewAsset: "IconPreviewPearl"),
            AppIconOption(id: "dawn", alternateName: "AppIconDawn", title: "晨曦", previewAsset: "IconPreviewDawn"),
            AppIconOption(id: "dusk", alternateName: "AppIconDusk", title: "暮色", previewAsset: "IconPreviewDusk"),
            AppIconOption(id: "tide", alternateName: "AppIconTide", title: "潮汐", previewAsset: "IconPreviewTide"),
        ]
    }

    var body: some View {
        Form {
            Section("应用图标") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                    ForEach(AppIconOption.all) { option in
                        let active = currentIconName == option.alternateName
                        Button {
                            selectAppIcon(option)
                        } label: {
                            VStack(spacing: 6) {
                                Image(option.previewAsset)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 58, height: 58)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(active ? accent : ScritaTheme.border(isDark: isDark), lineWidth: active ? 2.5 : 0.6)
                                    )
                                Text(option.title)
                                    .font(.caption.weight(active ? .semibold : .regular))
                                    .foregroundStyle(active ? accent : Color(.secondaryLabel))
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(option.title + "图标")
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .accessibilityIdentifier("appearance.icon." + option.id)
                    }
                }
                .padding(.vertical, 4)
            }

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
        .alert("无法切换图标", isPresented: Binding(get: { iconErrorMessage != nil }, set: { if !$0 { iconErrorMessage = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(iconErrorMessage ?? "")
        }
    }

    private func selectAppIcon(_ option: AppIconOption) {
        guard UIApplication.shared.supportsAlternateIcons else {
            iconErrorMessage = "当前设备不支持切换应用图标。"
            return
        }
        guard currentIconName != option.alternateName else { return }
        ScritaHaptics.selection(enabled: store.settings.enableHaptics)
        UIApplication.shared.setAlternateIconName(option.alternateName) { error in
            DispatchQueue.main.async {
                if let error {
                    iconErrorMessage = error.localizedDescription
                } else {
                    currentIconName = option.alternateName
                }
            }
        }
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
