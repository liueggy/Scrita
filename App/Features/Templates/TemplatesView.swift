import SwiftUI
import ScritaCore

struct TemplatesView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedCategory = "全部"
    @State private var navigationPath: [UUID] = []
    @State private var previewTemplate: WidgetProject?

    private let categories = ["全部", "图表", "桌面", "锁屏", "数据", "工具"]
    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    private var filteredTemplates: [WidgetProject] {
        let all = WidgetTemplates.allTemplates
        if selectedCategory == "全部" { return all }
        return all.filter { $0.category == selectedCategory }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(categories, id: \.self) { category in
                                Button {
                                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                    selectedCategory = category
                                } label: {
                                    Text(category)
                                        .scritaChipSurface(active: selectedCategory == category, height: 30)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    VStack(spacing: 12) {
                        ForEach(filteredTemplates) { template in
                            VStack(alignment: .leading, spacing: 10) {
                                Button {
                                    previewTemplate = template
                                } label: {
                                    WidgetLiveThumbnailView(
                                        project: template,
                                        family: template.preferredFamily == .large ? .medium : template.preferredFamily,
                                        wallpaper: .minimal
                                    )
                                    .frame(height: 128)
                                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                }
                                .buttonStyle(.plain)

                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(template.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                            .lineLimit(1)
                                        Text("\(template.category) · \(template.supportedFamilies.map(\.shortLabel).joined(separator: " "))")
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 8)

                                    HStack(spacing: 8) {
                                        Button {
                                            previewTemplate = template
                                        } label: {
                                            Text("预览")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                                .padding(.horizontal, 14)
                                                .frame(minHeight: 30, alignment: .center)
                                                .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                                        }
                                        .buttonStyle(.plain)

                                        Button {
                                            let cloned = store.cloneTemplate(template)
                                            ScritaHaptics.success(enabled: store.settings.enableHaptics)
                                            navigationPath.append(cloned.id)
                                        } label: {
                                            Text("使用")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 14)
                                                .frame(minHeight: 30, alignment: .center)
                                                .background(accent, in: Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 4)
                            }
                            .padding(10)
                            .scritaCardSurface(cornerRadius: 20)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 12)
            }
            .background(ScritaTheme.canvasBackground(isDark: isDark))
            .navigationTitle("模板")
            .navigationDestination(for: UUID.self) { id in
                StudioView(projectId: id)
            }
            .sheet(item: $previewTemplate) { tpl in
                TemplatePreviewSheet(template: tpl) {
                    let cloned = store.cloneTemplate(tpl)
                    ScritaHaptics.success(enabled: store.settings.enableHaptics)
                    previewTemplate = nil
                    navigationPath.append(cloned.id)
                }
            }
        }
    }
}

private struct TemplatePreviewSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let template: WidgetProject
    let onUse: () -> Void

    @State private var family: WidgetFamily = .medium
    @State private var wallpaper: WidgetWallpaper = .minimal
    @State private var output: ExecutedWidgetOutput?
    @State private var isRunning = false

    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                ScriptableStageView(
                    output: output,
                    family: family,
                    wallpaper: wallpaper,
                    finish: .standard,
                    isRunning: isRunning,
                    onTapURL: { urlStr in
                        Task { await handleTap(urlStr) }
                    },
                    onWidgetAction: { actionId, isOn in
                        Task { await handleWidgetAction(id: actionId, isOn: isOn) }
                    }
                )
                .padding(.horizontal, 16)

                HStack(spacing: 8) {
                    HStack(spacing: 2) {
                        ForEach(WidgetFamily.primaryStageChoices) { f in
                            Button {
                                ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                family = f
                                Task { await render() }
                            } label: {
                                Text(f == .accessoryRectangular ? "锁屏" : f.shortLabel)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(family == f ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                                    .padding(.horizontal, 11)
                                    .frame(height: 28, alignment: .center)
                                    .background(family == f ? accent.opacity(0.14) : Color.clear, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                    .scritaControlCapsule(interactive: true)

                    Spacer()

                    Button {
                        ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                        wallpaper = wallpaper.next
                    } label: {
                        Text(wallpaper.label)
                            .scritaChipSurface(active: false, height: 32)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(template.name)
                            .font(.headline)
                        Spacer()
                        Text(template.category)
                            .font(.caption.monospaced().weight(.semibold))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(accent.opacity(0.12), in: Capsule())
                    }
                    Text("点击预览组件内的按钮可直接体验原生交互与 URL 状态切换。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)

                Spacer()

                Button {
                    onUse()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus.square.fill")
                        Text("使用此模板创建组件")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .center)
                }
                .scritaPrimaryButton(tint: accent)
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .padding(.top, 12)
            .background(ScritaTheme.canvasBackground(isDark: isDark))
            .navigationTitle("模板预览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .onAppear {
                family = template.preferredFamily
                Task { await render() }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func render(queryParameters: [String: String] = [:], widgetAction: [String: Any]? = nil) async {
        isRunning = true
        output = await ScriptableRuntimeEngine.shared.execute(
            code: template.code,
            scriptName: "tpl_preview_\(template.name)",
            family: family,
            parameter: template.widgetParameter,
            queryParameters: queryParameters,
            widgetAction: widgetAction,
            isDark: isDark,
            allowLiveNetwork: false,
            timeoutSeconds: 5
        )
        isRunning = false
    }

    private func handleTap(_ urlStr: String) async {
        guard let comps = URLComponents(string: urlStr) else { return }
        var params: [String: String] = [:]
        for item in comps.queryItems ?? [] {
            if let v = item.value { params[item.name] = v }
        }
        guard !params.isEmpty else { return }
        ScritaHaptics.light(enabled: store.settings.enableHaptics)
        await render(queryParameters: params)
    }

    private func handleWidgetAction(id: String, isOn: Bool?) async {
        ScritaHaptics.light(enabled: store.settings.enableHaptics)
        if id == "__refresh__" {
            await render()
            return
        }
        var action: [String: Any] = ["id": id]
        if let isOn { action["isOn"] = isOn }
        await render(widgetAction: action)
    }
}
