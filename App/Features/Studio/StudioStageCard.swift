import SwiftUI
import ScritaCore

struct StudioStageCard: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var vm: StudioViewModel
    let accent: Color
    var onExpand: () -> Void

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        if vm.isStageCollapsed {
            Button(action: onExpand) {
                HStack(spacing: 10) {
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Text(vm.family.shortLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                    if let ms = vm.runtimeOutput?.result.durationMs {
                        Text("\(ms)ms")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    Text(vm.runtimeOutput?.result.errorMessage == nil ? "正常" : "报错")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(vm.runtimeOutput?.result.errorMessage == nil ? Color.green : Color.red)
                    Spacer()
                    Text("展开")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accent)
                }
                .padding(.horizontal, 10)
                .frame(height: 40)
                .scritaControlCapsule(interactive: true)
            }
            .buttonStyle(.plain)
        } else {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        vm.showRunSettings = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "slider.horizontal.3")
                            Text(vm.preview.networkEnabled && store.settings.allowLiveNetwork ? (vm.preview.mode == .automatic ? "可联网" : "联网") : "离线")
                        }
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 34)
                        .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("运行设置")
                    .accessibilityIdentifier("studio.runSettings")
                    .disabled(vm.isRunning)
                    Spacer(minLength: 0)
                    Button {
                        withAnimation(.easeInOut(duration: 0.22)) { vm.focusPreview.toggle() }
                    } label: {
                        Image(systemName: vm.focusPreview ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                            .frame(width: 32, height: 36)
                    }
                    .accessibilityLabel(vm.focusPreview ? "返回编辑" : "放大预览")
                    .accessibilityIdentifier("studio.focus")
                    Button { vm.showMatrixSheet = true } label: {
                        Image(systemName: "square.grid.2x2").frame(width: 32, height: 36)
                    }
                    .accessibilityLabel("对比尺寸")
                    .accessibilityIdentifier("studio.matrix")
                    Menu {
                        Button("分享预览图", systemImage: "square.and.arrow.up") { vm.exportPosterPNG() }
                            .disabled(vm.runtimeOutput?.result.widget == nil)
                        Picker("外观", selection: $vm.finish) {
                            ForEach(WidgetFinish.allCases) { item in Text(item.label).tag(item) }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle").frame(width: 34, height: 34)
                    }
                    .accessibilityLabel("外观与分享")
                    Button {
                        if vm.isRunning {
                            vm.preview.stop()
                        } else {
                            Task { await vm.runPreview(mode: .app) }
                        }
                    } label: {
                        Label(vm.isRunning ? "停止" : "应用运行", systemImage: vm.isRunning ? "stop.fill" : "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 36)
                            .foregroundStyle(.white)
                            .background(accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("studio.run")
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)

                ScriptableStageView(
                    output: vm.runtimeOutput,
                    family: vm.family,
                    wallpaper: vm.wallpaper,
                    finish: vm.finish,
                    isRunning: vm.isRunning,
                    expanded: vm.focusPreview,
                    onTapURL: { urlStr in
                        Task { await vm.handleWidgetTapURL(urlStr) }
                    },
                    onWidgetAction: { actionId, isOn in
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
                            Label("\(vm.lockWarnings.count)", systemImage: "exclamationmark.triangle")
                                .font(.caption.weight(.medium))
                                .padding(8)
                                .background(.regularMaterial, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(8)
                        .accessibilityLabel("锁屏预检，\(vm.lockWarnings.count) 条提示")
                    }
                }

                ScritaGlassContainer(spacing: 6) {
                    HStack(spacing: 6) {
                        HStack(spacing: 2) {
                            ForEach([WidgetFamily.small, .medium, .large]) { choice in
                                Button {
                                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                    vm.selectFamily(choice)
                                } label: {
                                    Text(choice == .small ? "小" : (choice == .medium ? "中" : "大"))
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 9)
                                        .frame(height: 28, alignment: .center)
                                        .foregroundStyle(vm.family == choice ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                                        .background(
                                            vm.family == choice ? accent.opacity(0.14) : Color.clear,
                                            in: Capsule()
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("studio.family." + choice.rawValue)
                                .accessibilityLabel(choice.displayName)
                            }

                            Menu {
                                ForEach(WidgetFamily.lockScreenChoices) { lf in
                                    Button(lf.displayName) {
                                        ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                        vm.selectFamily(lf)
                                    }
                                }
                            } label: {
                                Text(vm.family.isLockScreen ? "锁·" + vm.family.shortLabel : "锁屏")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .frame(height: 28, alignment: .center)
                                    .foregroundStyle(vm.family.isLockScreen ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                                    .background(
                                        vm.family.isLockScreen ? accent.opacity(0.14) : Color.clear,
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(vm.family.isLockScreen ? vm.family.displayName : "锁屏布局")
                            .accessibilityIdentifier("studio.lockFamilies")
                        }
                        .padding(2)
                        .frame(height: 32)
                        .scritaControlCapsule(interactive: true)

                        Spacer(minLength: 4)

                        Button {
                            ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                            vm.wallpaper = vm.wallpaper.next
                        } label: {
                            Text(vm.wallpaper.label)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                .padding(.horizontal, 7)
                                .frame(height: 32, alignment: .center)
                                .scritaControlCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)

                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                vm.showParameterBar.toggle()
                            }
                        } label: {
                            Text("参数")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(vm.showParameterBar ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                                .padding(.horizontal, 7)
                                .frame(height: 32, alignment: .center)
                                .scritaControlCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)

                        Button {
                            Task { await vm.runPreview(mode: .widget) }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption)
                                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                .frame(width: 32, height: 32)
                                .scritaControlCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("刷新组件")
                        .disabled(vm.isRunning)

                        Button {
                            withAnimation(.spring(duration: 0.28)) { vm.focusPreview = false; vm.isStageCollapsed = true }
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                .frame(width: 32, height: 32)
                                .scritaControlCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("折叠预览")
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)

                if vm.showParameterBar, vm.project != nil {
                    HStack(spacing: 8) {
                        Text("param")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                        TextField("node=tokyo", text: Binding(
                            get: { vm.project?.widgetParameter ?? "" },
                            set: { vm.project?.widgetParameter = $0 }
                        ))
                        .font(.caption.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        Button {
                            if let live = vm.project { store.updateProject(live) }
                            Task { await vm.runPreview() }
                        } label: {
                            Text("应用")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(height: 28)
                                .background(accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .scritaCardSurface(cornerRadius: 12)
                }
            }
        }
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
                        ProgressView("正在离线预览所有尺寸…")
                            .padding(.vertical, 48)
                    } else {
                        ForEach(WidgetFamily.allCases) { fam in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(fam.displayName)
                                        .font(.caption.weight(.semibold))
                                    Spacer()
                                    if let ms = vm.multiSizeOutputs[fam]?.result.durationMs {
                                        Text("\(ms)ms")
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                    Button("切换到此尺寸") {
                                        vm.selectFamily(fam)
                                        dismiss()
                                    }
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(accent)
                                }
                                ScriptableStageView(
                                    output: vm.multiSizeOutputs[fam],
                                    family: fam,
                                    wallpaper: vm.wallpaper,
                                    finish: vm.finish,
                                    isRunning: vm.isRenderingMatrix && vm.multiSizeOutputs[fam] == nil
                                )
                            }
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
