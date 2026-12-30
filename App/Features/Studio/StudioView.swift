import SwiftUI
import ScritaCore

struct StudioView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showSettings = false

    let projectId: UUID

    @State private var vm = StudioViewModel()
    // The composer is a UITextView. A FocusState without a SwiftUI .focused
    // target resets to false on redraw and dismisses the keyboard mid-word.
    @State private var isPromptFocused = false

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }
    private var isDark: Bool { colorScheme == .dark }

    private var workspaceSegments: [ScritaSegmentItem<StudioViewModel.WorkspaceTab>] {
        let issueCount = vm.diagnosticIssueCount
        let inspectorBadge: String? = issueCount > 0 ? "\(issueCount)" : nil
        let inspectorTint: Color? = issueCount > 0
            ? (vm.hasDiagnosticError ? ScritaTheme.signalRed(isDark: isDark) : ScritaTheme.signalAmber(isDark: isDark))
            : nil
        return [
            ScritaSegmentItem(
                id: .chat,
                title: "对话",
                accessibilityID: "studio.tab.chat"
            ),
            ScritaSegmentItem(
                id: .code,
                title: "代码",
                accessibilityID: "studio.tab.code"
            ),
            ScritaSegmentItem(
                id: .inspector,
                title: "检查",
                badge: inspectorBadge,
                badgeTint: inspectorTint,
                accessibilityID: "studio.tab.inspector"
            )
        ]
    }

    var body: some View {
        Group {
            if vm.project != nil {
                if vm.focusPreview {
                    StudioDeviceShowcaseView(vm: vm, accent: accent)
                        .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.985)))
                } else {
                    contentBody
                        .transition(reduceMotion ? .identity : .opacity)
                }
            } else {
                ProgressView()
            }
        }
        .scritaEntrance()
        .background(ScritaTheme.canvasBackground(isDark: isDark))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Menu {
                    Section("当前组件") {
                        Button("版本历史", systemImage: "clock.arrow.circlepath") {
                            vm.showHistorySheet = true
                        }
                        Button(vm.showParameterBar ? "隐藏参数栏" : "组件参数", systemImage: "slider.horizontal.3") {
                            isPromptFocused = false
                            withAnimation(reduceMotion ? nil : .spring(duration: 0.24, bounce: 0.1)) {
                                vm.isStageCollapsed = false
                                vm.showParameterBar.toggle()
                            }
                        }
                    }
                    Section("预览") {
                        Button(vm.showBlueprintGrid ? "隐藏标尺网格" : "显示标尺网格", systemImage: "ruler") {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                                vm.showBlueprintGrid.toggle()
                            }
                        }
                        .accessibilityIdentifier("studio.grid")

                        Button(vm.focusPreview ? "退出专注预览" : "放大预览", systemImage: "arrow.up.left.and.arrow.down.right") {
                            withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.1)) {
                                vm.focusPreview.toggle()
                            }
                        }
                        .accessibilityIdentifier("studio.focus")

                        Button("对比全部尺寸", systemImage: "square.grid.2x2") {
                            vm.showMatrixSheet = true
                        }
                        .accessibilityIdentifier("studio.matrix")

                        Button("刷新组件", systemImage: "arrow.clockwise") {
                            Task { await vm.runPreview(mode: .widget) }
                        }
                        .disabled(vm.isRunning)

                        Menu("预览背景", systemImage: "circle.lefthalf.filled") {
                            Button {
                                vm.wallpaperManuallyChosen = false
                                vm.wallpaper = isDark ? .obsidian : .minimal
                            } label: {
                                Label("跟随系统深浅色", systemImage: vm.wallpaperManuallyChosen ? "circle" : "checkmark.circle.fill")
                            }
                            Divider()
                            ForEach(WidgetWallpaper.allCases) { wp in
                                Button {
                                    vm.wallpaperManuallyChosen = true
                                    vm.wallpaper = wp
                                } label: {
                                    Label(wp.label, systemImage: (vm.wallpaperManuallyChosen && vm.wallpaper == wp) ? "checkmark.circle.fill" : "circle")
                                }
                            }
                        }

                        Picker("材质外观", selection: $vm.finish) {
                            ForEach(WidgetFinish.allCases) { item in
                                Text(item.label).tag(item)
                            }
                        }
                    }

                } label: {
                    HStack(spacing: 5) {
                        Text(vm.project?.name ?? "Scrita")
                            .font(.headline).lineLimit(1)
                        Image(systemName: "chevron.down.circle.fill")
                            .symbolRenderingMode(.hierarchical)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.primary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel((vm.project?.name ?? "Scrita") + "，组件与预览选项")
                .accessibilityIdentifier("studio.more")
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    isPromptFocused = false
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("全局设置")
                .accessibilityIdentifier("studio.settings")

                Button {
                    vm.showExportSheet = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("导出")
            }
        }
        .onAppear {
            vm.bind(store: store, projectId: projectId, isDark: isDark)
        }
        .onChange(of: store.settings.allowLiveNetwork) { _, allowed in
            if !allowed {
                vm.preview.networkEnabled = false
                vm.preview.stop()
            }
        }
        .onChange(of: colorScheme) { _, newScheme in
            vm.updateColorScheme(isDark: newScheme == .dark)
        }
        .onDisappear {
            vm.cleanup()
        }
        .onChange(of: vm.workspaceTab) { _, tab in
            if tab != .chat { isPromptFocused = false }
        }
        .onChange(of: isPromptFocused) { _, focused in
            // Dismissing the keyboard to open a choice card should not expand
            // the preview over the card. A layout preview expands explicitly.
            guard focused || vm.localCard == nil else { return }
            withAnimation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.1)) {
                vm.isStageCollapsed = focused
            }
        }
        .previewInteractions(vm.preview)
        .sheet(isPresented: $vm.showAITools, onDismiss: {
            if let action = vm.pendingAssistantAction {
                vm.pendingAssistantAction = nil
                vm.perform(action)
            }
        }) {
            AssistantToolsSheet(vm: vm)
        }
        .sheet(isPresented: $vm.showRunSettings) {
            RunSettingsSheet(vm: vm)
        }
        .sheet(isPresented: $vm.showSystemSettings) {
            NavigationStack {
                SystemAccessView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { vm.showSystemSettings = false }
                        }
                    }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(presented: true)
        }
        .sheet(isPresented: $vm.showModelPicker, onDismiss: { vm.connectionHint = nil }) {
            ModelPickerSheet(connectionHint: vm.connectionHint)
        }
        .sheet(isPresented: $vm.showExportSheet) {
            if let project = vm.project {
                ExportSheet(
                    project: project,
                    onApplyFix: { fixed in
                        vm.updateCode(fixed)
                        Task { await vm.runPreview() }
                    },
                    onExportPoster: {
                        vm.exportPosterPNG()
                    }
                )
            }
        }
        .sheet(isPresented: $vm.showHistorySheet) {
            if let project = vm.project {
                VersionHistorySheet(
                    project: project,
                    onRestore: { snapshot in
                        vm.restoreSnapshot(snapshot)
                    },
                    onSaveSnapshot: { note in
                        vm.saveManualSnapshot(note: note)
                    }
                )
            }
        }
        .sheet(isPresented: $vm.showMatrixSheet) {
            MultiSizeMatrixSheet(vm: vm, accent: accent)
        }
        .sheet(isPresented: $vm.showLogsSheet) {
            NavigationStack {
                AppLogsView()
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("关闭") { vm.showLogsSheet = false }
                        }
                    }
            }
        }
        .sheet(item: Binding(
            get: { vm.posterShareURL.map { ShareFileItem(url: $0) } },
            set: { if $0 == nil { vm.posterShareURL = nil } }
        )) { item in
            ActivityView(items: [item.url])
        }
    }

    private var stage: some View {
        StudioStageCard(vm: vm, accent: accent) {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.1)) {
                vm.isStageCollapsed = false
                isPromptFocused = false
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    private var contentBody: some View {
        VStack(spacing: 8) {
            stage

            if let err = vm.runtimeOutput?.result.errorMessage {
                let errLine = vm.runtimeOutput?.result.errorLine
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.octagon.fill")
                        .foregroundStyle(ScritaTheme.signalRed(isDark: isDark))
                    Text(errLine.map { "L\($0) · \(err)" } ?? err)
                        .font(.caption.monospaced())
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let errLine {
                        Button {
                            vm.jumpToCodeLine(errLine)
                        } label: {
                            Text("定位")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                .padding(.horizontal, 9)
                                .frame(height: 26)
                                .background(ScritaTheme.cardBackground(isDark: isDark), in: Capsule())
                        }
                        .buttonStyle(.scritaPressable)
                    }
                    Button {
                        vm.triggerAIFix(errorMessage: err, line: errLine)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                            Text("修复")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(accent, in: Capsule())
                    }
                    .buttonStyle(.scritaPressable)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(ScritaTheme.signalRed(isDark: isDark).opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(ScritaTheme.signalRed(isDark: isDark).opacity(0.26), lineWidth: 0.75)
                )
                .padding(.horizontal, 12)
                .transition(reduceMotion ? .identity : .move(edge: .top).combined(with: .opacity))
            }

            ScritaSegmentedBar(
                items: workspaceSegments,
                selection: $vm.workspaceTab,
                accent: accent,
                height: 40
            )
            .padding(.horizontal, 12)

            Group {
                switch vm.workspaceTab {
                case .chat:
                    StudioChatPane(
                        vm: vm,
                        accent: accent,
                        isPromptFocused: $isPromptFocused
                    )
                case .code:
                    StudioCodePane(vm: vm, accent: accent)
                case .inspector:
                    StudioInspectorPane(vm: vm, accent: accent)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Commercial Device Bezel Showcase & Interactive Sandbox Mode (`vm.focusPreview == true`).
private struct StudioDeviceShowcaseView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var vm: StudioViewModel
    let accent: Color

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                showcaseHeaderBar
                    .padding(.horizontal, 12)
                    .padding(.top, 4)

                deviceBezelFrame
                    .padding(.horizontal, 12)

                // 6-Swatch Studio Backdrop Audition Bar
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("桌面环境与材质")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                        Spacer()
                        HStack(spacing: 4) {
                            ForEach(WidgetFinish.allCases) { item in
                                let active = vm.finish == item
                                Button {
                                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                    vm.finish = item
                                } label: {
                                    Text(item.label)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(active ? ScritaTheme.inkOnPrimary(isDark: isDark) : ScritaTheme.inkSecondary(isDark: isDark))
                                        .padding(.horizontal, 8)
                                        .frame(height: 24)
                                        .background(active ? ScritaTheme.inkPrimary(isDark: isDark) : ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    HStack(spacing: 10) {
                        ForEach(WidgetWallpaper.allCases) { wp in
                            let selected = vm.wallpaper == wp
                            Button {
                                ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                                    vm.wallpaperManuallyChosen = true
                                    vm.wallpaper = wp
                                }
                            } label: {
                                VStack(spacing: 5) {
                                    Circle()
                                        .fill(ScriptableStageView.swatchColor(for: wp))
                                        .frame(width: 28, height: 28)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(selected ? accent : ScritaTheme.border(isDark: isDark), lineWidth: selected ? 2 : 0.75)
                                        )
                                    Text(wp.label)
                                        .font(.system(size: 10, weight: selected ? .semibold : .regular))
                                        .foregroundStyle(selected ? accent : ScritaTheme.inkSecondary(isDark: isDark))
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.scritaPressable)
                        }
                    }
                }
                .padding(14)
                .scritaCardSurface(cornerRadius: 18)
                .padding(.horizontal, 12)

                // Telemetry & Recent Console Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(vm.family.displayName)
                                .font(.headline)
                            Text("\(Int(vm.family.previewSize.width)) × \(Int(vm.family.previewSize.height)) pt · \(vm.preview.mode == .app ? "应用运行" : "组件预览")")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            vm.exportPosterPNG()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "square.and.arrow.up")
                                Text("海报")
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                            .padding(.horizontal, 11)
                            .frame(height: 30)
                            .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                        }
                        .buttonStyle(.scritaPressable)
                        .disabled(vm.runtimeOutput?.result.widget == nil)

                        Button {
                            withAnimation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.1)) {
                                vm.focusPreview = false
                            }
                        } label: {
                            Text("返回编辑")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(accent, in: Capsule())
                        }
                        .buttonStyle(.scritaPressable)
                    }

                    if let result = vm.runtimeOutput?.result, !result.logs.isEmpty {
                        Divider()
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(result.logs.suffix(6)) { item in
                                Text(verbatim: item.message)
                                    .font(.caption.monospaced())
                                    .textSelection(.enabled)
                                    .foregroundStyle(item.level == .error ? ScritaTheme.signalRed(isDark: isDark) : .secondary)
                            }
                        }
                    }
                }
                .padding(14)
                .scritaCardSurface(cornerRadius: 18)
                .padding(.horizontal, 12)
                .padding(.bottom, 16)
            }
        }
    }

    private var showcaseHeaderBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(WidgetFamily.allCases) { fam in
                    let active = vm.family == fam
                    Button {
                        ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                        vm.selectFamily(fam)
                    } label: {
                        Text(fam.shortLabel)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(active ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                            .frame(width: 28, height: 28)
                            .background(active ? accent.opacity(0.14) : Color.clear, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(ScritaTheme.cardBackground(isDark: isDark), in: Capsule())
            .overlay(Capsule().strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75))

            Spacer()

            Button {
                vm.showBlueprintGrid.toggle()
            } label: {
                Image(systemName: "ruler")
                    .font(.caption.weight(.semibold))
                    .scritaIconCircle(size: 32, active: vm.showBlueprintGrid, accent: accent)
            }
            .buttonStyle(.scritaPressable)
            .accessibilityLabel("标尺网格")

            Button {
                withAnimation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.1)) {
                    vm.focusPreview = false
                }
            } label: {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.caption.weight(.semibold))
                    .scritaIconCircle(size: 32, active: true, accent: accent)
            }
            .buttonStyle(.scritaPressable)
            .accessibilityLabel("退出专注预览")
            .accessibilityIdentifier("studio.focus")
        }
    }

    /// Realistic iPhone bezel showcase frame with Dynamic Island, status header, live interactive stage, and Home Indicator.
    private var deviceBezelFrame: some View {
        let lightWall = ScriptableStageView.isLightBackdrop(vm.wallpaper)
        let chromeInk = lightWall ? Color(hex: "#181817") : Color.white

        return VStack(spacing: 0) {
            ZStack {
                ScriptableStageView.wallpaperView(for: vm.wallpaper)

                VStack(spacing: 0) {
                    // Simulated iPhone Dynamic Island + status bar
                    HStack {
                        Text("9:41")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Spacer()
                        Capsule()
                            .fill(Color.black)
                            .frame(width: 84, height: 22)
                            .overlay(
                                Circle()
                                    .fill(Color(hex: "#1C2438"))
                                    .frame(width: 8, height: 8)
                                    .padding(.trailing, 8),
                                alignment: .trailing
                            )
                        Spacer()
                        HStack(spacing: 4) {
                            Image(systemName: "cellularbars")
                            Image(systemName: "wifi")
                            Image(systemName: "battery.100")
                        }
                        .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(chromeInk.opacity(0.86))
                    .padding(.horizontal, 22)
                    .padding(.top, 12)
                    .allowsHitTesting(false)

                    ScriptableStageView(
                        output: vm.runtimeOutput,
                        family: vm.family,
                        wallpaper: vm.wallpaper,
                        finish: vm.finish,
                        isRunning: vm.isRunning,
                        expanded: true,
                        showBlueprintGrid: vm.showBlueprintGrid,
                        onTapURL: { urlStr in
                            Task { await vm.handleWidgetTapURL(urlStr) }
                        },
                        onWidgetAction: { actionId, isOn in
                            vm.flashStageToast(actionId == "__refresh__" ? "已刷新组件" : "已触发 · \(actionId)")
                            Task { await vm.handleWidgetAction(id: actionId, isOn: isOn) }
                        }
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 0))
                    .overlay(Color.clear)

                    // Simulated iOS Home Indicator
                    Capsule()
                        .fill(chromeInk.opacity(0.32))
                        .frame(width: 112, height: 4)
                        .padding(.bottom, 10)
                        .padding(.top, 4)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            .padding(7)
            .background(
                RoundedRectangle(cornerRadius: 42, style: .continuous)
                    .fill(isDark ? Color(hex: "#222220") : Color(hex: "#262523"))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 42, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: .black.opacity(isDark ? 0.45 : 0.16), radius: 18, y: 8)
        }
    }
}
