import SwiftUI
import ScritaCore

struct StudioStageCard: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var familyNamespace

    @Bindable var vm: StudioViewModel
    let accent: Color
    var onExpand: () -> Void

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        Group {
            if vm.isStageCollapsed {
                collapsedBar
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            } else {
                expandedStage
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.99, anchor: .top)))
            }
        }
    }

    // MARK: - Collapsed Mini-Stage Bar

    private var collapsedBar: some View {
        HStack(spacing: 10) {
            Button(action: onExpand) {
                HStack(spacing: 10) {
                    miniPreviewThumb
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(vm.family.displayName)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                            Text("\(Int(vm.family.previewSize.width))×\(Int(vm.family.previewSize.height))")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(ScritaTheme.inkTertiary(isDark: isDark))
                        }
                        HStack(spacing: 5) {
                            Circle()
                                .fill(vm.runtimeOutput?.result.errorMessage == nil
                                      ? ScritaTheme.signalGreen(isDark: isDark)
                                      : ScritaTheme.signalRed(isDark: isDark))
                                .frame(width: 6, height: 6)
                            Text(vm.runtimeOutput?.result.errorMessage == nil ? "正常" : "报错")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(vm.runtimeOutput?.result.errorMessage == nil
                                                 ? ScritaTheme.signalGreen(isDark: isDark)
                                                 : ScritaTheme.signalRed(isDark: isDark))
                            if let ms = vm.runtimeOutput?.result.durationMs {
                                Text("· \(ms)ms")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                            }
                        }
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        Text("展开")
                            .font(.caption.weight(.semibold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(accent)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(accent.opacity(0.12), in: Capsule())
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.scritaPressable(scale: 0.985))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .scritaCardSurface(cornerRadius: 16)
    }

    private var miniPreviewThumb: some View {
        ZStack {
            ScriptableStageView.wallpaperView(for: vm.wallpaper)
            if let widget = vm.runtimeOutput?.result.widget, !vm.family.isLockScreen {
                let s = vm.family.previewSize
                let scale = min(42.0 / CGFloat(s.width), 28.0 / CGFloat(s.height))
                RenderedWidgetCard(
                    widget: widget,
                    canvasImages: vm.runtimeOutput?.canvasImages ?? [:],
                    family: vm.family,
                    finish: vm.finish,
                    isDark: isDark
                )
                .scaleEffect(max(0.06, scale))
                .allowsHitTesting(false)
            } else {
                Image(systemName: vm.family.isLockScreen ? "lock.fill" : "square.grid.2x2.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ScriptableStageView.ink(for: vm.wallpaper).opacity(0.75))
            }
        }
        .frame(width: 48, height: 32)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75)
        )
    }

    // MARK: - Expanded Studio Stage

    private var expandedStage: some View {
        VStack(spacing: 8) {
            topInstrumentBar
            stageCanvas
            bottomControlDock
            if vm.showParameterBar, vm.project != nil {
                parameterDrawer
                    .transition(reduceMotion ? .identity : .move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private var topInstrumentBar: some View {
        let isLiveNet = vm.preview.networkEnabled && store.settings.allowLiveNetwork
        let netText = isLiveNet ? (vm.preview.mode == .automatic ? "可联网" : "联网") : "离线"

        return HStack(spacing: 8) {
            Button {
                vm.showRunSettings = true
            } label: {
                HStack(spacing: 5) {
                    ScritaStatusPulseDot(
                        color: isLiveNet ? ScritaTheme.signalGreen(isDark: isDark) : ScritaTheme.inkTertiary(isDark: isDark),
                        pulsing: isLiveNet && vm.isRunning,
                        size: 6
                    )
                    Text(netText)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                    if let ms = vm.runtimeOutput?.result.durationMs {
                        Text("· \(ms)ms")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                            .contentTransition(.numericText())
                    }
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(ScritaTheme.cardBackground(isDark: isDark), in: Capsule())
                .overlay(Capsule().strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75))
            }
            .buttonStyle(.scritaPressable)
            .accessibilityLabel("运行设置")
            .accessibilityIdentifier("studio.runSettings")
            .disabled(vm.isRunning)

            Spacer(minLength: 4)

            // Grouped precision tools capsule (Ruler / Matrix / Showcase / Finish)
            HStack(spacing: 2) {
                Button {
                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                        vm.showBlueprintGrid.toggle()
                    }
                } label: {
                    Image(systemName: "ruler")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(vm.showBlueprintGrid ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                        .frame(width: 28, height: 28)
                        .background(vm.showBlueprintGrid ? accent.opacity(0.14) : Color.clear, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("标尺网格")
                .accessibilityIdentifier("studio.grid")

                Button {
                    vm.showMatrixSheet = true
                } label: {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("对比尺寸")
                .accessibilityIdentifier("studio.matrix")

                Button {
                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.1)) {
                        vm.focusPreview.toggle()
                    }
                } label: {
                    Image(systemName: vm.focusPreview ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(vm.focusPreview ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(vm.focusPreview ? "返回编辑" : "放大预览")
                .accessibilityIdentifier("studio.focus")

                Menu {
                    Button("分享预览海报", systemImage: "square.and.arrow.up") {
                        vm.exportPosterPNG()
                    }
                    .disabled(vm.runtimeOutput?.result.widget == nil)

                    Button("同步到桌面组件", systemImage: "apps.iphone") {
                        WidgetBridgeService.shared.syncCatalog(
                            projects: store.projects,
                            allowLiveNetwork: store.settings.allowLiveNetwork
                        )
                        vm.flashStageToast("已同步并刷新桌面组件")
                    }

                    Divider()

                    Picker("材质外观", selection: $vm.finish) {
                        ForEach(WidgetFinish.allCases) { item in
                            Text(item.label).tag(item)
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("外观与分享")
            }
            .padding(.horizontal, 3)
            .frame(height: 32)
            .background(ScritaTheme.cardBackground(isDark: isDark), in: Capsule())
            .overlay(Capsule().strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75))

            Button {
                ScritaHaptics.light(enabled: store.settings.enableHaptics)
                if vm.isRunning {
                    vm.preview.stop()
                } else {
                    Task { await vm.runPreview(mode: .app) }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: vm.isRunning ? "stop.fill" : "play.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text(vm.isRunning ? "停止" : "应用运行")
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 12)
                .frame(height: 32)
                .foregroundStyle(.white)
                .background(accent, in: Capsule())
            }
            .buttonStyle(.scritaPressable)
            .accessibilityLabel(vm.isRunning ? "停止" : "应用运行")
            .accessibilityIdentifier("studio.run")
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private var stageCanvas: some View {
        ScriptableStageView(
            output: vm.runtimeOutput,
            family: vm.family,
            wallpaper: vm.wallpaper,
            finish: vm.finish,
            isRunning: vm.isRunning,
            expanded: vm.focusPreview,
            showBlueprintGrid: vm.showBlueprintGrid,
            onTapURL: { urlStr in
                Task { await vm.handleWidgetTapURL(urlStr) }
            },
            onWidgetAction: { actionId, isOn in
                vm.flashStageToast(actionId == "__refresh__" ? "已刷新组件" : "已触发 · \(actionId)")
                Task { await vm.handleWidgetAction(id: actionId, isOn: isOn) }
            }
        )
        .allowsHitTesting(vm.preview.actionsEnabled && !vm.isRunning)
        .overlay(alignment: .topTrailing) {
            if !vm.lockWarnings.isEmpty && !vm.isRunning {
                Button {
                    vm.focusPreview = false
                    vm.inspectorTab = .preflight
                    vm.workspaceTab = .inspector
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                        Text("\(vm.lockWarnings.count)")
                            .font(.caption2.monospacedDigit().weight(.bold))
                    }
                    .foregroundStyle(ScritaTheme.signalAmber(isDark: isDark))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(ScritaTheme.cardBackground(isDark: isDark).opacity(0.94), in: Capsule())
                    .overlay(Capsule().strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75))
                }
                .buttonStyle(.scritaPressable)
                .padding(8)
                .accessibilityLabel("锁屏预检，\(vm.lockWarnings.count) 条提示")
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = vm.stageToast {
                HStack(spacing: 5) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(accent)
                    Text(toast)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(ScritaTheme.cardBackground(isDark: isDark).opacity(0.95), in: Capsule())
                .overlay(Capsule().strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75))
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                .padding(.bottom, 8)
                .allowsHitTesting(false)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var bottomControlDock: some View {
        let hasParam = !(vm.project?.widgetParameter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

        return ScritaGlassContainer(spacing: 6) {
            HStack(spacing: 6) {
                // Animated matchedGeometryEffect family switcher
                HStack(spacing: 2) {
                    ForEach([WidgetFamily.small, .medium, .large]) { choice in
                        let active = vm.family == choice
                        Button {
                            ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                            withAnimation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.14)) {
                                vm.selectFamily(choice)
                            }
                        } label: {
                            Text(choice == .small ? "小" : (choice == .medium ? "中" : "大"))
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .frame(height: 26, alignment: .center)
                                .foregroundStyle(active ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                                .background {
                                    if active {
                                        Capsule()
                                            .fill(accent.opacity(0.14))
                                            .matchedGeometryEffect(id: "stage.family.pill", in: familyNamespace)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("studio.family." + choice.rawValue)
                        .accessibilityLabel(choice.displayName)
                    }

                    Menu {
                        ForEach(WidgetFamily.lockScreenChoices) { lf in
                            Button(lf.displayName) {
                                ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                withAnimation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.14)) {
                                    vm.selectFamily(lf)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Text(vm.family.isLockScreen ? "锁·" + vm.family.shortLabel : "锁屏")
                                .font(.caption.weight(.semibold))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 8, weight: .bold))
                                .opacity(0.6)
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 26, alignment: .center)
                        .foregroundStyle(vm.family.isLockScreen ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                        .background {
                            if vm.family.isLockScreen {
                                Capsule()
                                    .fill(accent.opacity(0.14))
                                    .matchedGeometryEffect(id: "stage.family.pill", in: familyNamespace)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(vm.family.isLockScreen ? vm.family.displayName : "锁屏布局")
                    .accessibilityIdentifier("studio.lockFamilies")
                }
                .padding(3)
                .frame(height: 32)
                .scritaControlCapsule(interactive: true)

                Spacer(minLength: 4)

                // Visual swatch backdrop switcher (tap cycles, long-press picks directly)
                Button {
                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                        vm.wallpaper = vm.wallpaper.next
                    }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(ScriptableStageView.swatchColor(for: vm.wallpaper))
                            .frame(width: 11, height: 11)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.22), lineWidth: 0.6))
                        Text(vm.wallpaper.label)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 32, alignment: .center)
                    .scritaControlCapsule(interactive: true)
                }
                .buttonStyle(.scritaPressable)
                .contextMenu {
                    ForEach(WidgetWallpaper.allCases) { wp in
                        Button {
                            vm.wallpaper = wp
                        } label: {
                            Label(wp.label, systemImage: vm.wallpaper == wp ? "checkmark.circle.fill" : "circle")
                        }
                    }
                }

                // Parameter drawer toggle with active dot
                Button {
                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.24, bounce: 0.1)) {
                        vm.showParameterBar.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        if hasParam {
                            Circle()
                                .fill(accent)
                                .frame(width: 5, height: 5)
                        }
                        Text("参数")
                            .font(.caption.weight(.medium))
                    }
                    .foregroundStyle(vm.showParameterBar ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                    .padding(.horizontal, 9)
                    .frame(height: 32, alignment: .center)
                    .scritaControlCapsule(interactive: true)
                }
                .buttonStyle(.scritaPressable)

                Button {
                    ScritaHaptics.light(enabled: store.settings.enableHaptics)
                    Task { await vm.runPreview(mode: .widget) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                        .rotationEffect(.degrees(vm.isRunning && !reduceMotion ? 180 : 0))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: vm.isRunning)
                        .frame(width: 32, height: 32)
                        .scritaControlCapsule(interactive: true)
                }
                .buttonStyle(.scritaPressable)
                .accessibilityLabel("刷新组件")
                .disabled(vm.isRunning)

                Button {
                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.1)) {
                        vm.focusPreview = false
                        vm.isStageCollapsed = true
                    }
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                        .frame(width: 32, height: 32)
                        .scritaControlCapsule(interactive: true)
                }
                .buttonStyle(.scritaPressable)
                .accessibilityLabel("折叠预览")
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }

    private var parameterDrawer: some View {
        HStack(spacing: 8) {
            Text("args")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(accent)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

            TextField("传入 widgetParameter（如 node=tokyo）", text: Binding(
                get: { vm.project?.widgetParameter ?? "" },
                set: { vm.project?.widgetParameter = $0 }
            ))
            .font(.caption.monospaced())
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            if !(vm.project?.widgetParameter.isEmpty ?? true) {
                Button {
                    vm.project?.widgetParameter = ""
                    if let live = vm.project { store.updateProject(live) }
                    Task { await vm.runPreview() }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Button {
                if let live = vm.project { store.updateProject(live) }
                ScritaHaptics.light(enabled: store.settings.enableHaptics)
                Task { await vm.runPreview() }
            } label: {
                Text("应用")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(accent, in: Capsule())
            }
            .buttonStyle(.scritaPressable)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .scritaCardSurface(cornerRadius: 14)
    }
}

struct MultiSizeMatrixSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var vm: StudioViewModel
    let accent: Color

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if vm.isRenderingMatrix && vm.multiSizeOutputs.isEmpty {
                        VStack(spacing: 10) {
                            ProgressView()
                            Text("正在离线渲染 6 种尺寸…")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 56)
                    } else {
                        ForEach(WidgetFamily.allCases) { fam in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(fam.displayName)
                                        .font(.subheadline.weight(.semibold))
                                    Text("\(Int(fam.previewSize.width))×\(Int(fam.previewSize.height)) pt")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    if let ms = vm.multiSizeOutputs[fam]?.result.durationMs {
                                        Text("\(ms)ms")
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                    Button {
                                        vm.selectFamily(fam)
                                        dismiss()
                                    } label: {
                                        Text("切换到此尺寸")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(accent)
                                            .padding(.horizontal, 10)
                                            .frame(height: 26)
                                            .background(accent.opacity(0.12), in: Capsule())
                                    }
                                    .buttonStyle(.scritaPressable)
                                }
                                ScriptableStageView(
                                    output: vm.multiSizeOutputs[fam],
                                    family: fam,
                                    wallpaper: vm.wallpaper,
                                    finish: vm.finish,
                                    isRunning: vm.isRenderingMatrix && vm.multiSizeOutputs[fam] == nil,
                                    showAmbientSlots: false
                                )
                            }
                            .padding(12)
                            .scritaCardSurface(cornerRadius: 20)
                        }
                    }
                }
                .padding(16)
            }
            .background(ScritaTheme.canvasBackground(isDark: isDark))
            .navigationTitle("全尺寸矩阵")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .task {
                await vm.renderMultiSizeMatrix()
            }
        }
        .presentationDetents([.large])
    }
}
