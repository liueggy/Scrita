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
                // Metadata & action bar above the widget stage (never overlaps the card)
                HStack(spacing: 6) {
                    HStack(spacing: 5) {
                        Text(vm.isGenerating ? "更新中" : vm.family.displayName)
                            .font(.caption2.weight(.semibold))
                        if let ms = vm.runtimeOutput?.result.durationMs, !vm.isRunning {
                            Text("· \(ms)ms")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                    .padding(.horizontal, 10)
                    .frame(height: 28, alignment: .center)
                    .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())

                    Spacer()

                    Button {
                        ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                        vm.finish = vm.finish.next
                    } label: {
                        Text(vm.finish.label)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                            .padding(.horizontal, 10)
                            .frame(height: 28, alignment: .center)
                            .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        vm.showMatrixSheet = true
                    } label: {
                        Image(systemName: "square.grid.2x2")
                            .font(.caption2.weight(.semibold))
                            .scritaIconCircle(size: 28, active: false, accent: accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("多尺寸矩阵")

                    Button {
                        vm.exportPosterPNG()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.caption2.weight(.semibold))
                            .scritaIconCircle(size: 28, active: false, accent: accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("分享预览图")
                }
                .padding(.horizontal, 2)

                ScriptableStageView(
                    output: vm.runtimeOutput,
                    family: vm.family,
                    wallpaper: vm.wallpaper,
                    finish: vm.finish,
                    isRunning: vm.isRunning,
                    onTapURL: { urlStr in
                        Task { await vm.handleWidgetTapURL(urlStr) }
                    },
                    onWidgetAction: { actionId, isOn in
                        Task { await vm.handleWidgetAction(id: actionId, isOn: isOn) }
                    }
                )

                ScritaGlassContainer(spacing: 6) {
                    HStack(spacing: 6) {
                        HStack(spacing: 2) {
                            ForEach([WidgetFamily.small, .medium, .large]) { choice in
                                Button {
                                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                    vm.family = choice
                                    Task { await vm.runPreview() }
                                } label: {
                                    Text(choice.shortLabel)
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
                            }

                            Menu {
                                ForEach(WidgetFamily.lockScreenChoices) { lf in
                                    Button(lf.displayName) {
                                        ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                        vm.family = lf
                                        Task { await vm.runPreview() }
                                    }
                                }
                            } label: {
                                Text("锁屏")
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
                                .padding(.horizontal, 10)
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
                                .padding(.horizontal, 10)
                                .frame(height: 32, alignment: .center)
                                .scritaControlCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)

                        Button {
                            Task { await vm.runPreview() }
                        } label: {
                            Image(systemName: "play.fill")
                                .font(.caption)
                                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                .frame(width: 32, height: 32)
                                .scritaControlCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("重新运行")

                        Button {
                            withAnimation(.spring(duration: 0.28)) { vm.isStageCollapsed = true }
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
                        ProgressView("正在并行预览所有尺寸…")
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
                                        vm.family = fam
                                        dismiss()
                                        Task { await vm.runPreview() }
                                    }
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(accent)
                                }
                                ScriptableStageView(
                                    output: vm.multiSizeOutputs[fam],
                                    family: fam,
                                    wallpaper: vm.wallpaper,
                                    finish: vm.finish,
                                    isRunning: vm.isRenderingMatrix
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
