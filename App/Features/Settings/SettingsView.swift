import SwiftUI
import UniformTypeIdentifiers
import ScritaCore

/// The editor presents this same hub above its current session. Navigation
/// stays local to the sheet so backing out never recreates the editor.
struct SettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(VoiceAssets.enabledKey) private var holdEnabled = true
    @AppStorage(VoiceAssets.languageKey) private var language = "zh-Hans"
    @State private var query = ""
    @State private var widgetConnected = false
    var presented = false

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }

    var body: some View {
        let matches = SettingsSearch(query)
        NavigationStack {
            VStack(spacing: 0) {
                ScritaSearchBar(text: $query, prompt: "搜索设置、开关或权限", id: "settings.search")
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 4)
                GeometryReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            if matches.isActive { searchResults(matches) }
                            else { home(width: proxy.size.width) }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, matches.isActive ? 12 : 2)
                        .padding(.bottom, 28)
                    }
                    .id(matches.isActive)
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .scritaEntrance()
            .background(Color(.systemGroupedBackground))
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: SettingsPage.self) { page in
                SettingsDetail(page: page, capability: matches.capability)
            }
            .toolbar {
                if presented {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { dismiss() }.accessibilityIdentifier("settings.done")
                    }
                }
            }
            .onAppear {
                widgetConnected = WidgetBridgeService.shared.status().isConnected
                VoiceAssets.shared.refreshPermission()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { VoiceAssets.shared.refreshPermission() }
            }
        }
        .tint(accent)
    }

    @ViewBuilder
    private func home(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                groupTitle(SettingsPage.Group.shortcuts.rawValue)
                Spacer(minLength: 0)
                NavigationLink(value: SettingsPage.switches) {
                    HStack(spacing: 5) {
                        Image(systemName: "switch.2")
                        Text(SettingsPage.switches.rawValue)
                        Image(systemName: "chevron.right").font(.caption2.bold())
                    }
                    .font(.subheadline.weight(.medium))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("settings." + SettingsPage.switches.id)
            }
            .padding(.horizontal, 5)
            let count = typeSize.isAccessibilitySize || width < 350 ? 1 : (width >= 800 && typeSize <= .large ? 4 : 2)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: count), spacing: 10) {
                ForEach(SettingsPage.entries(in: .shortcuts)) { page in
                    shortcut(page)
                }
            }
        }

        ForEach([SettingsPage.Group.models, .workspace, .data], id: \.self) { group in
            pageGroup(group.rawValue, pages: SettingsPage.entries(in: group))
        }

        HStack(spacing: 9) {
            Image("ScritaLogo").resizable().frame(width: 26, height: 26)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .accessibilityHidden(true)
            Text("Scrita").font(.subheadline.weight(.semibold))
            Text(ScritaBuild.displayVersion).font(.footnote.monospacedDigit())
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func searchResults(_ results: SettingsSearch) -> some View {
        if results.pages.isEmpty && results.switches.isEmpty {
            ContentUnavailableView {
                Label("未找到设置", systemImage: "magnifyingglass")
            } description: {
                Text("试试「麦克风」「联网」或「API Key」")
            } actions: {
                Button("清空搜索") { query = "" }.accessibilityIdentifier("settings.resetSearch")
            }
            .padding(.top, 18)
        }
        if !results.switches.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                groupTitle("直接调整").padding(.leading, 6)
                VStack(spacing: 0) {
                    ForEach(results.switches) { option in
                        if option != results.switches.first { Divider() }
                        PreferenceToggle(option, showContext: true).padding(.vertical, 9)
                    }
                }
                .padding(.horizontal, 15)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
            }
        }
        if !results.pages.isEmpty {
            pageGroup("相关设置", pages: results.pages, capability: results.capability)
        }
    }

    private func groupTitle(_ title: String) -> some View {
        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }

    private func shortcut(_ page: SettingsPage) -> some View {
        let state = summary(page)
        return NavigationLink(value: page) {
            HStack(spacing: 10) {
                ScritaIconBadge(symbol: page.symbol, tint: page.color, size: 35, filled: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(page.rawValue).font(.subheadline.weight(.semibold))
                    Text(state).font(.caption).foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.scritaPressable)
        .accessibilityLabel(page.rawValue)
        .accessibilityValue(state)
        .accessibilityIdentifier("settings." + page.id)
    }

    private func pageGroup(_ title: String, pages: [SettingsPage], capability: SystemCapability? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            groupTitle(title).padding(.leading, 6)
            VStack(spacing: 0) {
                ForEach(pages) { page in
                    if page != pages.first { Divider().padding(.leading, 56) }
                    let detail = page == .system ? (capability?.title ?? summary(page)) : summary(page)
                    NavigationLink(value: page) {
                        HStack(spacing: 11) {
                            ScritaIconBadge(symbol: page.symbol, tint: page.color, size: 30)
                            let layout = typeSize.isAccessibilitySize
                                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
                                : AnyLayout(HStackLayout(spacing: 8))
                            layout {
                                Text(page.rawValue).layoutPriority(1)
                                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                                if !detail.isEmpty {
                                    Text(detail).font(.subheadline)
                                        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                                        .foregroundStyle(page == .account && detail == "登录" ? accent : Color.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 15)
                        .padding(.vertical, 10)
                        .frame(minHeight: 55)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.scritaPressable(scale: 0.989))
                    .accessibilityLabel(page.rawValue)
                    .accessibilityValue(detail)
                    .accessibilityIdentifier("settings." + page.id)
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func summary(_ page: SettingsPage) -> String {
        let settings = store.settings
        switch page {
        case .voice:
            return VoiceAssets.shared.summary(enabled: holdEnabled, language: language)
        case .runtime: return settings.allowLiveNetwork ? "按次开启联网" : "仅限离线"
        case .tools:
            if settings.studio.functionCalling { return "默认允许调用" }
            return settings.studio.shareSummary ? "默认共享摘要" : "默认不共享"
        case .system: return "已开 \(settings.studio.system.count) / \(SystemCapability.allCases.count) 项"
        case .account: return store.chatGPT.connectionLabel
        case .providers:
            if store.chatGPT.active == nil, let model = store.activeProviderAndModel { return model.model.label }
            return "API Key 与模型"
        case .generation: return "思考 · " + settings.reasoningEffort.label
        case .knowledge: return "\(settings.knowledgeItems.filter(\.isEnabled).count) 项启用"
        case .homeWidget: return widgetConnected ? "共享已连接" : "内置模式"
        case .appearance: return settings.appearance.label + " · " + settings.accentDisplayName
        case .editor: return "\(settings.editorFontSize) pt"
        case .export: return settings.jumpMode.label
        case .diagnostics:
            let log = AppLogger.shared
            return log.errorCount > 0 ? "\(log.errorCount) 个错误" : "\(log.entries.count) 条"
        case .storage: return store.cacheSizeLabel
        case .switches: return "\(SettingsSwitch.allCases.count) 项"
        }
    }
}

extension SettingsPage {
    var symbol: String {
        switch self {
        case .voice: return "waveform"
        case .runtime: return "network"
        case .tools: return "sparkles"
        case .system: return "hand.raised.fill"
        case .account: return "person.crop.circle"
        case .providers: return "cpu"
        case .generation: return "text.bubble"
        case .knowledge: return "books.vertical"
        case .homeWidget: return "apps.iphone"
        case .editor: return "curlybraces"
        case .appearance: return "paintpalette"
        case .export: return "arrow.up.right.square"
        case .diagnostics: return "doc.text.magnifyingglass"
        case .storage: return "externaldrive"
        case .switches: return "switch.2"
        }
    }

    var color: Color {
        switch self {
        case .voice, .generation, .knowledge: return .indigo
        case .runtime, .homeWidget, .export: return .blue
        case .system: return .orange
        case .tools, .account, .providers: return .teal
        case .appearance: return .pink
        default: return .secondary
        }
    }
}

struct SettingsDetail: View {
    let page: SettingsPage
    var capability: SystemCapability? = nil
    @ViewBuilder var body: some View {
        switch page {
        case .voice: VoicePreferencesView()
        case .runtime: RuntimePreferencesView()
        case .tools: AssistantPreferencesView()
        case .system: SystemAccessView(focus: capability)
        case .account: ChatGPTAccountsView()
        case .providers: ProvidersSettingsView()
        case .generation: GenerationSettingsView()
        case .knowledge: KnowledgeSkillsView()
        case .homeWidget: HomeWidgetSettingsView()
        case .editor: CodePreferencesView()
        case .appearance: AppearanceSettingsView()
        case .export: ScriptableSettingsView()
        case .diagnostics: AppLogsView()
        case .storage: StorageSettingsView()
        case .switches: FeatureDefaultsView()
        }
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
            Section("界面与反馈") {
                PreferenceToggle(.motion)
                PreferenceToggle(.compact)
                PreferenceToggle(.haptics)
            }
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
                                store.persistLocalSettings()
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
                    set: { store.settings.appearance = $0; store.persistLocalSettings() }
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
        .navigationTitle(SettingsPage.appearance.rawValue)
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
                store.persistLocalSettings()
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
                PreferenceToggle(.saver)

                Picker(selection: Binding(
                    get: { store.settings.reasoningEffort },
                    set: { store.settings.reasoningEffort = $0; store.persistLocalSettings() }
                )) {
                    ForEach(ReasoningEffort.allCases) { level in
                        Text(level.label).tag(level)
                    }
                } label: {
                    Label("思考程度", systemImage: "brain")
                }

                PreferenceToggle(.reasoning)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("采样温度", systemImage: "slider.horizontal.3")
                        Spacer()
                        Text(String(format: "%.1f", store.settings.temperature))
                            .font(.subheadline.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: Binding(
                        get: { store.settings.temperature },
                        set: { store.settings.temperature = $0; store.persistLocalSettings() }
                    ), in: 0...1.5, step: 0.1)
                }

                PreferenceToggle(.stream)
            } header: {
                Text("参数")
            } footer: {
                Text("省 Token 模式会精简参考资料和旧对话，优先只修改必要的代码。")
            }

            Section {
                TextEditor(text: Binding(
                    get: { store.settings.systemPromptExtra },
                    set: { store.settings.systemPromptExtra = $0; store.persistLocalSettings() }
                ))
                .frame(minHeight: 140)

                if store.settings.systemPromptExtra != AppSettings().systemPromptExtra {
                    Button("恢复默认提示词") {
                        store.settings.systemPromptExtra = AppSettings().systemPromptExtra
                        store.persistLocalSettings()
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

struct ScriptableSettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Form {
            Section {
                Picker(selection: Binding(
                    get: { store.settings.jumpMode },
                    set: { store.settings.jumpMode = $0; store.persistLocalSettings() }
                )) {
                    ForEach(ScriptableJumpMode.allCases) { m in
                        Text(m.label).tag(m)
                    }
                } label: {
                    Label("默认跳转", systemImage: "arrow.up.right")
                }

                Picker(selection: Binding(
                    get: { store.settings.exportFilenameMode },
                    set: { store.settings.exportFilenameMode = $0; store.persistLocalSettings() }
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
