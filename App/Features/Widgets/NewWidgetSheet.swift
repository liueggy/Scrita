import SwiftUI
import ScritaCore

struct NewWidgetSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let onCreated: (UUID) -> Void

    @State private var name = "新组件"
    @State private var category = "桌面"
    @State private var family: WidgetFamily = .medium
    @State private var selectedPresetId = ThemePreset.system.id
    @State private var initialPrompt = ""
    @State private var lockPreview: ExecutedWidgetOutput?
    @State private var loadingLockPreview = false

    private let categories = ["桌面", "图表", "锁屏", "数据", "工具"]
    private let quickPrompts: [(label: String, prompt: String)] = [
        ("服务器延迟", "做一个 Nothing 点阵风服务器延迟监控，显示节点、延迟和 CPU/内存点阵条，支持点击切换节点。"),
        ("极简倒数日", "做一个极简暖纸风倒数日，大号等宽数字显示剩余天数，底部带点阵进度条。"),
        ("今日日程", "读取 CalendarEvent.today() 和 Reminder.allIncomplete() 展示接下来的 2 条日程和待办。"),
        ("习惯打卡", "做一个支持 iOS 17 原生点击 +1 打卡的每日习惯卡片，持久化本地状态。")
    ]

    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }
    private var selectedPreset: ThemePreset {
        ThemePreset.all.first(where: { $0.id == selectedPresetId }) ?? ThemePreset.system
    }

    private var previewBg: Color {
        selectedPreset.isSystem
            ? Color(hex: isDark ? "#0B0B0B" : "#F4F1EA")
            : Color(hex: selectedPreset.background)
    }

    private var previewFg: Color {
        selectedPreset.isSystem
            ? Color(hex: isDark ? "#F5F5F2" : "#141414")
            : Color(hex: selectedPreset.foreground)
    }

    private var previewMuted: Color {
        selectedPreset.isSystem
            ? Color(hex: isDark ? "#6E6E6A" : "#9A958A")
            : Color(hex: selectedPreset.muted)
    }

    private var previewAccent: Color { Color(hex: selectedPreset.accent) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 12) {
                        Group {
                            if family.isLockScreen {
                                ScriptableStageView(
                                    output: lockPreview, family: family, wallpaper: isDark ? .obsidian : .minimal,
                                    finish: .standard, isRunning: loadingLockPreview
                                )
                                .task(id: [family.rawValue, name, selectedPreset.id, String(isDark)]) {
                                    await renderLockPreview()
                                }
                            } else {
                                homeScreenSample
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(WidgetFamily.allCases) { f in
                                    let active = family == f
                                    Button {
                                        ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                        withAnimation(.spring(duration: 0.28, bounce: 0.14)) {
                                            family = f
                                        }
                                    } label: {
                                        Text(f.shortLabel)
                                            .scritaChipSurface(active: active, height: 28)
                                    }
                                    .buttonStyle(.scritaPressable(scale: 0.95))
                                }
                            }
                            .padding(.horizontal, 2)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
                }

                Section("基本信息") {
                    TextField("组件名称", text: $name)

                    Picker("分类", selection: $category) {
                        ForEach(categories, id: \.self) { Text($0).tag($0) }
                    }

                    Picker("默认尺寸", selection: $family) {
                        ForEach(WidgetFamily.allCases) { f in
                            Text(f.displayName).tag(f)
                        }
                    }
                }

                Section("风格主题") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(ThemePreset.all) { preset in
                                let active = selectedPresetId == preset.id
                                Button {
                                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                    withAnimation(.spring(duration: 0.24)) {
                                        selectedPresetId = preset.id
                                    }
                                } label: {
                                    VStack(spacing: 5) {
                                        ZStack(alignment: .bottomLeading) {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(Color(hex: preset.background))
                                            HStack(spacing: 4) {
                                                RoundedRectangle(cornerRadius: 2)
                                                    .fill(Color(hex: preset.foreground))
                                                    .frame(width: 24, height: 4)
                                                Circle()
                                                    .fill(Color(hex: preset.accent))
                                                    .frame(width: 7, height: 7)
                                            }
                                            .padding(8)
                                        }
                                        .frame(width: 66, height: 42)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .strokeBorder(active ? accent : ScritaTheme.border(isDark: isDark), lineWidth: active ? 2 : 0.75)
                                        )
                                        Text(preset.name)
                                            .font(.caption2.weight(active ? .semibold : .regular))
                                            .foregroundStyle(active ? accent : .secondary)
                                    }
                                }
                                .buttonStyle(.scritaPressable(scale: 0.95))
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section {
                    TextField("描述想要的组件功能或布局", text: $initialPrompt, axis: .vertical)
                        .lineLimit(2...4)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickPrompts, id: \.label) { item in
                                Button {
                                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                    initialPrompt = item.prompt
                                } label: {
                                    Text(item.label)
                                        .scritaChipSurface(active: initialPrompt == item.prompt, height: 28)
                                }
                                .buttonStyle(.scritaPressable(scale: 0.95))
                            }
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    Text("AI 初始指令（可选）")
                } footer: {
                    Text(store.activeProviderAndModel == nil
                         ? "没有选定模型时，初始指令会留在对话草稿中。"
                         : "创建后会将初始指令发给当前模型。留空可直接进入工作室。")
                }

                Section {
                    Button {
                        createAndOpen()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: initialPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "plus.square.fill" : "sparkles")
                            Text("创建并进入工作台")
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 42, alignment: .center)
                        .background(accent, in: Capsule())
                    }
                    .buttonStyle(.scritaPressable)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background(ScritaTheme.canvasBackground(isDark: isDark))
            .navigationTitle("新建组件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .onAppear {
            family = store.settings.defaultPreviewFamily
        }
    }

    private var homeScreenSample: some View {
        let isSmall = family == .small
        let isLarge = family == .large
        return HStack {
            if isSmall { Spacer(minLength: 0) }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(projectName)
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(previewMuted)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(family.shortLabel)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(previewAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(previewAccent.opacity(0.14), in: Capsule())
                }
                Spacer(minLength: 6)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(isSmall ? "01" : "18MS")
                        .font(.system(size: isSmall ? 34 : 40, weight: .bold, design: .monospaced))
                        .foregroundStyle(previewFg)
                    Circle()
                        .fill(previewAccent)
                        .frame(width: 8, height: 8)
                }
                if isLarge {
                    HStack(spacing: 8) {
                        ForEach(["CPU 24%", "MEM 51%", "NET OK"], id: \.self) { metric in
                            Text(metric)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(previewMuted)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(previewMuted.opacity(0.12), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                    }
                }
                HStack(spacing: 4) {
                    ForEach(0..<(isSmall ? 8 : 14), id: \.self) { idx in
                        Circle()
                            .fill(idx < (isSmall ? 5 : 9) ? previewFg : previewMuted.opacity(0.30))
                            .frame(width: 6, height: 6)
                    }
                    Spacer(minLength: 4)
                    if !isSmall {
                        Text(selectedPreset.name)
                            .font(.caption2.monospaced())
                            .foregroundStyle(previewMuted)
                    }
                }
            }
            .padding(16)
            .frame(width: isSmall ? 160 : nil, height: isLarge ? 192 : (isSmall ? 160 : 144))
            .frame(maxWidth: isSmall ? nil : .infinity)
            .background(previewBg, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(previewMuted.opacity(0.28), lineWidth: 0.75)
            )
            .shadow(color: .black.opacity(isDark ? 0.28 : 0.05), radius: 10, y: 4)
            if isSmall { Spacer(minLength: 0) }
        }
    }

    private var projectName: String {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? "新组件" : value
    }

    private func renderLockPreview() async {
        loadingLockPreview = true
        try? await Task.sleep(for: .milliseconds(120))
        guard !Task.isCancelled else { return }
        let result = await ScriptableRuntimeEngine.shared.execute(
            code: ThemePreset.makeStarterWidgetCode(name: projectName, preset: selectedPreset),
            scriptName: projectName, family: family, parameter: "", isDark: isDark,
            allowLiveNetwork: false, timeoutSeconds: 4
        )
        guard !Task.isCancelled else { return }
        lockPreview = result
        loadingLockPreview = false
    }

    private func createAndOpen() {
        let finalName = projectName
        let code = ThemePreset.makeStarterWidgetCode(name: finalName, preset: selectedPreset)
        let prompt = initialPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let created = store.createProject(
            name: finalName,
            code: code,
            category: category,
            family: family,
            initialPrompt: prompt.isEmpty ? nil : prompt
        )
        ScritaHaptics.success(enabled: store.settings.enableHaptics)
        dismiss()
        onCreated(created.id)
    }
}
