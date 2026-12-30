import SwiftUI
import ScritaCore

/// The switchboard, search results and detail screens edit the same settings.
/// Only the network policy is part of the catalog shared with the widget.
struct PreferenceToggle: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(VoiceAssets.enabledKey) private var holdEnabled = true
    let option: SettingsSwitch
    var showContext = false

    init(_ option: SettingsSwitch, showContext: Bool = false) {
        self.option = option
        self.showContext = showContext
    }

    private var value: Binding<Bool> {
        Binding {
            if let path = option.keyPath { return store.settings[keyPath: path] }
            return holdEnabled
        } set: { newValue in
            if option == .hold {
                holdEnabled = newValue
                if !newValue { VoiceAssets.shared.stop() }
                return
            }
            store.setPreference(option, to: newValue)
        }
    }

    private var note: String? {
        switch option {
        case .motion where reduceMotion: return "系统已启用减弱动态效果，进入动画已暂停"
        case .network: return "手动运行需另开本次联网。此项也影响桌面组件。"
        case .summary: return "新会话默认值 · 不含凭据和原始日志"
        case .functions: return "新会话默认值 · 查阅资料可能增加模型费用"
        case .logs: return "修复时可将运行日志随指令发给模型"
        case .stream: return "用于 API 服务商，ChatGPT 始终流式回复"
        case .snapshot: return "AI 修改代码时自动保存版本"
        case .hold: return "松手填入草稿，上滑松手取消"
        default:
            if option.isSessionDefault { return "新会话默认值" }
            return showContext ? option.page.rawValue : nil
        }
    }

    private var identifier: String {
        switch option {
        case .hold: return "voice.enabled"
        case .compact: return "features.compact"
        case .motion: return "features.motion"
        default: return "features." + option.id
        }
    }

    var body: some View {
        Toggle(isOn: value) {
            VStack(alignment: .leading, spacing: 3) {
                Text(option.rawValue).foregroundStyle(.primary)
                if let note {
                    Text(note).font(.caption).foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 3)
        }
        .accessibilityIdentifier(identifier)
    }
}

struct FeatureDefaultsView: View {
    @Environment(ScritaStore.self) private var store
    private let sections: [SettingsPage] = [.voice, .runtime, .tools, .generation, .appearance, .editor]

    var body: some View {
        Form {
            ForEach(sections) { page in
                Section {
                    ForEach(SettingsSwitch.allCases.filter { $0.page == page }) { option in
                        PreferenceToggle(option)
                    }
                    if page == .voice {
                        NavigationLink("模型与麦克风") { VoicePreferencesView() }
                            .accessibilityIdentifier("features.voiceSetup")
                    } else if page == .runtime {
                        // Keep the consent explanation, sample and switch together.
                        NavigationLink {
                            SystemAccessView()
                        } label: {
                            LabeledContent("系统接口与权限") {
                                Text("已开 \(store.settings.studio.system.count) / \(SystemCapability.allCases.count) 项")
                                    .font(.subheadline).monospacedDigit()
                            }
                        }
                        .accessibilityIdentifier("features.permissions")
                    }
                } header: {
                    Text(page.rawValue)
                } footer: {
                    if page == .voice {
                        Text("关闭长按会隐藏对话中的语音入口，保留已下载的模型。")
                    } else if page == .runtime {
                        Text("新会话默认值只影响下次打开的工作室。自动预览始终离线。")
                    }
                }
            }
        }
        .navigationTitle(SettingsPage.switches.rawValue)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct RuntimePreferencesView: View {
    @Environment(ScritaStore.self) private var store

    var body: some View {
        Form {
            Section {
                PreferenceToggle(.network)
            } header: {
                Text("联网权限")
            } footer: {
                Text("每次打开工作室都从离线开始。允许联网后，在预览旁点「离线」选择是否为本次运行联网。自动预览始终离线。")
            }
            Section("预览") {
                PreferenceToggle(.autoPreview)
                Picker("新建组件尺寸", selection: Binding(
                    get: { store.settings.defaultPreviewFamily },
                    set: { store.settings.defaultPreviewFamily = $0; store.persistLocalSettings() }
                )) {
                    ForEach(WidgetFamily.allCases) { family in
                        Text(family.isLockScreen ? family.displayName : family.shortLabel).tag(family)
                    }
                }
                Picker("请求与等待超时", selection: Binding(
                    get: { store.settings.scriptTimeoutSeconds },
                    set: { store.settings.scriptTimeoutSeconds = $0; store.persistLocalSettings() }
                )) {
                    ForEach([5, 10, 30], id: \.self) { Text("\($0) 秒").tag($0) }
                }
            }
            Section {
                PreferenceToggle(.interactions)
                PreferenceToggle(.dialogs)
            } header: {
                Text("工作室交互")
            } footer: {
                Text("已打开的工作室保留本次会话选择。")
            }
        }
        .navigationTitle(SettingsPage.runtime.rawValue)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AssistantPreferencesView: View {
    var body: some View {
        Form {
            Section {
                PreferenceToggle(.summary)
                PreferenceToggle(.functions)
            } header: {
                Text("打开工作室时")
            } footer: {
                Text("当前会话请在对话框下方点「AI 工具」调整。函数调用适用于兼容的服务商，模型可查阅内置资料和已共享的摘要。")
            }
            Section {
                PreferenceToggle(.logs)
            } header: {
                Text("AI 修复")
            } footer: {
                Text("代码和对话仍会随指令发送。实时联网、账户登录和系统授权由你操作。")
            }
        }
        .navigationTitle("AI 工具默认值")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct CodePreferencesView: View {
    @Environment(ScritaStore.self) private var store
    var body: some View {
        Form {
            Section("文字") {
                Picker("字号", selection: Binding(
                    get: { store.settings.editorFontSize },
                    set: { store.settings.editorFontSize = $0; store.persistLocalSettings() }
                )) {
                    ForEach([12, 13, 14, 15, 16], id: \.self) { Text("\($0) pt").tag($0) }
                }
                PreferenceToggle(.wrap)
                PreferenceToggle(.contrast)
            }
            Section("版本") {
                PreferenceToggle(.snapshot)
            }
        }
        .navigationTitle(SettingsPage.editor.rawValue)
        .navigationBarTitleDisplayMode(.inline)
    }
}
