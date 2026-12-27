import SwiftUI
import ScritaCore

struct StudioView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let projectId: UUID

    @State private var vm = StudioViewModel()
    @FocusState private var isPromptFocused: Bool

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }
    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        Group {
            if vm.project != nil {
                contentBody
            } else {
                ProgressView()
            }
        }
        .background(ScritaTheme.canvasBackground(isDark: isDark))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button {
                    vm.showHistorySheet = true
                } label: {
                    HStack(spacing: 6) {
                        Text(vm.project?.name ?? "Scrita")
                            .font(.headline)
                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                            .lineLimit(1)
                        Text("v\(vm.project?.currentVersion ?? 1)")
                            .font(.caption2.monospaced().weight(.semibold))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(accent.opacity(0.12), in: Capsule())
                    }
                }
                .buttonStyle(.plain)
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    store.selectedTab = 3
                    dismiss()
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("设置")

                Button {
                    vm.showHistorySheet = true
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .accessibilityLabel("版本历史")

                Button {
                    vm.showExportSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Text("导出")
                            .font(.subheadline.weight(.semibold))
                        Image(systemName: "arrow.up.right")
                            .font(.caption2.weight(.bold))
                    }
                    .padding(.horizontal, 4)
                }
                .scritaPrimaryButton(tint: accent)
            }
        }
        .onAppear {
            vm.bind(store: store, projectId: projectId, isDark: isDark)
        }
        .onChange(of: colorScheme) { _, newScheme in
            vm.updateColorScheme(isDark: newScheme == .dark)
        }
        .onDisappear {
            vm.cleanup()
        }
        .onChange(of: isPromptFocused) { _, focused in
            withAnimation(.spring(duration: 0.28)) {
                vm.isStageCollapsed = focused
            }
        }
        .sheet(isPresented: $vm.showModelPicker) {
            ModelPickerSheet {
                store.selectedTab = 3
                dismiss()
            }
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

    private var contentBody: some View {
        VStack(spacing: 8) {
            StudioStageCard(vm: vm, accent: accent) {
                withAnimation(.spring(duration: 0.28)) {
                    vm.isStageCollapsed = false
                    isPromptFocused = false
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            if let err = vm.runtimeOutput?.result.errorMessage {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(vm.runtimeOutput?.result.errorLine.map { "Line \($0) · \(err)" } ?? err)
                        .font(.caption.monospaced())
                        .lineLimit(1)
                    Spacer()
                    Button {
                        vm.triggerAIFix(errorMessage: err, line: vm.runtimeOutput?.result.errorLine)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                            Text("修复")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.red.opacity(0.28), lineWidth: 0.75))
                .padding(.horizontal, 12)
            }

            Picker("工作区", selection: $vm.workspaceTab) {
                ForEach(StudioViewModel.WorkspaceTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)

            Group {
                switch vm.workspaceTab {
                case .chat:
                    StudioChatPane(
                        vm: vm,
                        accent: accent,
                        isPromptFocused: $isPromptFocused,
                        onOpenSettings: {
                            store.selectedTab = 3
                            dismiss()
                        }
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
