import SwiftUI
import ScritaCore

struct TemplatesView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedCategory = "全部"
    @State private var navigationPath: [UUID] = []
    @State private var previewTemplate: WidgetProject?

    @State private var templates = WidgetTemplates.allTemplates
    private let categories = ["全部", "图表", "桌面", "锁屏", "数据", "工具"]
    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    private var filteredTemplates: [WidgetProject] {
        let all = templates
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
                                .accessibilityIdentifier("templates.category." + category)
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
                                        .accessibilityIdentifier("template.preview." + template.name)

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
            .navigationBarTitleDisplayMode(.inline)
            .scritaEntrance()
            .navigationDestination(for: UUID.self) { id in
                StudioView(projectId: id)
            }
            .sheet(item: $previewTemplate) { tpl in
                TemplatePreviewSheet(template: tpl) { selectedFamily in
                    var chosen = tpl
                    chosen.preferredFamily = selectedFamily
                    let cloned = store.cloneTemplate(chosen)
                    ScritaHaptics.success(enabled: store.settings.enableHaptics)
                    previewTemplate = nil
                    navigationPath.append(cloned.id)
                }
            }
        }
    }
}

struct TemplatePreviewSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let template: WidgetProject
    let onUse: (WidgetFamily) -> Void

    @State private var family: WidgetFamily = .medium
    @State private var wallpaper: WidgetWallpaper = .minimal
    @State private var session = PreviewSession()

    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ScriptableStageView(
                        output: session.output,
                        family: family,
                        wallpaper: wallpaper,
                        finish: .standard,
                        isRunning: session.isRunning,
                        expanded: family == .large || family.isLockScreen,
                        onTapURL: { urlStr in
                            Task { await handleTap(urlStr) }
                        },
                        onWidgetAction: { actionId, isOn in
                            Task { await handleWidgetAction(id: actionId, isOn: isOn) }
                        }
                    )
                    .allowsHitTesting(!session.isRunning)
                    .padding(.horizontal, 16)

                    HStack(spacing: 8) {
                        HStack(spacing: 2) {
                            ForEach(WidgetFamily.allCases) { f in
                                Button {
                                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                    family = f
                                    Task { await render() }
                                } label: {
                                    Text(f.shortLabel)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(family == f ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                                        .padding(.horizontal, 8)
                                        .frame(height: 32, alignment: .center)
                                        .background(family == f ? accent.opacity(0.14) : Color.clear, in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(f.displayName)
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
                        Text(family.isLockScreen
                             ? "锁屏使用单色显示。点按组件可运行脚本。创建时保留尺寸，不复制试用数据。"
                             : "点按组件内的控件体验交互，或用应用运行打开脚本菜单。试用状态不会复制到新组件。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Toggle("实时网络", isOn: $session.networkEnabled)
                                .fixedSize()
                                .accessibilityIdentifier("template.network")
                                .disabled(session.isRunning || !store.settings.allowLiveNetwork)
                            Spacer()
                            Button {
                                if session.isRunning { session.stop() }
                                else { Task { await render(mode: .app) } }
                            } label: {
                                Label(session.isRunning ? "停止" : "应用运行", systemImage: session.isRunning ? "stop.fill" : "play.fill")
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("template.run")
                        }
                        if !store.settings.allowLiveNetwork {
                            Text("全局设置已关闭实时网络。").foregroundStyle(.secondary)
                        }
                        if let error = session.output?.result.errorMessage {
                            Text(error).foregroundStyle(.red)
                                .accessibilityIdentifier("template.error")
                        }
                        if let last = session.output?.requests.last {
                            Text(last.summary).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline)
                    .padding(14)
                    .scritaCardSurface(cornerRadius: 16)
                    .padding(.horizontal, 16)

                    Button {
                        onUse(family)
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
            }
            .padding(.top, 12)
            .background(ScritaTheme.canvasBackground(isDark: isDark))
            .navigationTitle("模板预览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }.accessibilityIdentifier("template.close")
                }
            }
            .previewInteractions(session)
            .onDisappear { session.reset() }
            .onAppear {
                session.dialogsEnabled = store.settings.studio.dialogs
                session.actionsEnabled = store.settings.studio.interactions
                family = template.preferredFamily
                Task { await render() }
            }
        }
        .presentationDetents([.large])
    }

    private func render(mode: PreviewSession.Mode = .automatic, query: [String: String] = [:],
                        action: [String: Any]? = nil) async {
        await session.render(project: template, family: family, isDark: isDark, settings: store.settings,
                             mode: mode, query: query, action: action)
    }

    private func handleTap(_ urlStr: String) async {
        guard let params = session.handleLink(urlStr, allowNetwork: store.settings.allowLiveNetwork) else { return }
        ScritaHaptics.light(enabled: store.settings.enableHaptics)
        await render(mode: .app, query: params)
    }

    private func handleWidgetAction(id: String, isOn: Bool?) async {
        guard session.canPerformAction() else { return }
        ScritaHaptics.light(enabled: store.settings.enableHaptics)
        var action: [String: Any] = ["id": id]
        if let isOn { action["isOn"] = isOn }
        await render(mode: .widget, action: id == "__refresh__" ? nil : action)
    }
}
