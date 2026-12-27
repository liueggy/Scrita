import SwiftUI
import ScritaCore

struct StudioStageCard: View {
    @Environment(ScritaStore.self) private var store
    @Bindable var vm: StudioViewModel
    let accent: Color
    var onExpand: () -> Void

    var body: some View {
        if vm.isStageCollapsed {
            Button(action: onExpand) {
                HStack(spacing: 10) {
                    Image(systemName: "square.grid.2x2.fill")
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Text(vm.family.shortLabel)
                        .font(.caption.weight(.semibold))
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
                .padding(.vertical, 6)
                .scritaControlCapsule(interactive: true)
            }
            .buttonStyle(.plain)
        } else {
            VStack(spacing: 8) {
                ScriptableStageView(
                    output: vm.runtimeOutput,
                    family: vm.family,
                    wallpaper: vm.wallpaper,
                    finish: vm.finish,
                    isRunning: vm.isRunning,
                    onTapURL: { urlStr in
                        Task { await vm.handleWidgetTapURL(urlStr) }
                    }
                )
                .overlay(alignment: .top) {
                    HStack(spacing: 6) {
                        HStack(spacing: 5) {
                            Text(vm.isGenerating ? "更新中" : vm.family.displayName)
                                .font(.caption2.weight(.semibold))
                            if let ms = vm.runtimeOutput?.result.durationMs, !vm.isRunning {
                                Text("· \(ms)ms")
                                    .font(.caption2.monospacedDigit())
                                    .opacity(0.8)
                            }
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.32), in: Capsule())

                        Spacer()

                        Button {
                            ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                            vm.finish = vm.finish.next
                        } label: {
                            Text(vm.finish.label)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.black.opacity(0.32), in: Capsule())
                        }

                        Button {
                            vm.showMatrixSheet = true
                        } label: {
                            Image(systemName: "square.grid.2x2")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(6)
                                .background(.black.opacity(0.32), in: Circle())
                        }
                        .accessibilityLabel("多尺寸矩阵")

                        Button {
                            vm.exportPosterPNG()
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(6)
                                .background(.black.opacity(0.32), in: Circle())
                        }
                        .accessibilityLabel("分享预览图")
                    }
                    .padding(10)
                }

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
                                        .padding(.vertical, 6)
                                        .foregroundStyle(vm.family == choice ? accent : .primary)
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
                                    .padding(.vertical, 6)
                                    .foregroundStyle(vm.family.isLockScreen ? accent : .primary)
                                    .background(
                                        vm.family.isLockScreen ? accent.opacity(0.14) : Color.clear,
                                        in: Capsule()
                                    )
                            }
                        }
                        .padding(3)
                        .scritaControlCapsule(interactive: true)

                        Spacer(minLength: 4)

                        Button(vm.wallpaper.label) {
                            ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                            vm.wallpaper = vm.wallpaper.next
                        }
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .scritaControlCapsule(interactive: true)

                        Button("参数") {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                vm.showParameterBar.toggle()
                            }
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(vm.showParameterBar ? accent : .primary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .scritaControlCapsule(interactive: true)

                        Button {
                            Task { await vm.runPreview() }
                        } label: {
                            Image(systemName: "play.fill")
                                .font(.caption)
                                .frame(width: 28, height: 28)
                        }
                        .scritaControlCapsule(interactive: true)
                        .accessibilityLabel("重新运行")

                        Button {
                            withAnimation(.spring(duration: 0.28)) { vm.isStageCollapsed = true }
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.caption.weight(.semibold))
                                .frame(width: 28, height: 28)
                        }
                        .scritaControlCapsule(interactive: true)
                        .accessibilityLabel("折叠预览")
                    }
                }

                if vm.showParameterBar, vm.project != nil {
                    HStack(spacing: 8) {
                        Text("param")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                        TextField("node=tokyo-01", text: Binding(
                            get: { vm.project?.widgetParameter ?? "" },
                            set: { vm.project?.widgetParameter = $0 }
                        ))
                        .font(.caption.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        Button("应用") {
                            if let live = vm.project { store.updateProject(live) }
                            Task { await vm.runPreview() }
                        }
                        .font(.caption.weight(.semibold))
                        .scritaPrimaryButton(tint: accent)
                        .controlSize(.small)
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
            .background(Color(.systemGroupedBackground))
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
