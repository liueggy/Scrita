import SwiftUI
import UIKit
import ScritaCore

struct StudioInspectorPane: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var vm: StudioViewModel
    let accent: Color

    private var isDark: Bool { colorScheme == .dark }

    @State private var confirmReset = false

    private var inspectorSegments: [ScritaSegmentItem<StudioViewModel.InspectorTab>] {
        let logCount = vm.runtimeOutput?.result.logs.count ?? 0
        let reqCount = vm.runtimeOutput?.requests.count ?? 0
        let issueCount = vm.diagnosticIssueCount
        return [
            ScritaSegmentItem(
                id: .console,
                title: "控制台",
                badge: logCount > 0 ? "\(logCount)" : nil
            ),
            ScritaSegmentItem(
                id: .network,
                title: "请求",
                badge: reqCount > 0 ? "\(reqCount)" : nil
            ),
            ScritaSegmentItem(
                id: .sandbox,
                title: "沙盒",
                badge: (vm.sandboxFiles.count + vm.sandboxKV.count) > 0 ? "\(vm.sandboxFiles.count + vm.sandboxKV.count)" : nil
            ),
            ScritaSegmentItem(
                id: .preflight,
                title: "预检",
                badge: issueCount > 0 ? "\(issueCount)" : nil,
                badgeTint: issueCount > 0 ? (vm.hasDiagnosticError ? ScritaTheme.signalRed(isDark: isDark) : ScritaTheme.signalAmber(isDark: isDark)) : nil
            )
        ]
    }

    private var refreshSummary: String {
        if let ms = vm.runtimeOutput?.result.widget?.refreshAfterTimestampMs {
            let mins = max(1, Int(round((ms / 1000.0 - Date().timeIntervalSince1970) / 60.0)))
            return mins > 0 && mins <= 360 ? "~\(mins)m" : Date(timeIntervalSince1970: ms / 1000).formatted(date: .omitted, time: .shortened)
        }
        return "系统默认"
    }

    var body: some View {
        VStack(spacing: 8) {
            // 3-Tile Nothing Instrument Readout
            HStack(spacing: 6) {
                ScritaMetricTile(
                    label: "RENDER",
                    value: (vm.runtimeOutput?.result.durationMs).map { "\($0) ms" } ?? "--",
                    statusColor: vm.runtimeOutput?.result.errorMessage == nil
                        ? ScritaTheme.signalGreen(isDark: isDark)
                        : ScritaTheme.signalRed(isDark: isDark)
                )
                ScritaMetricTile(
                    label: "TREE",
                    value: "\(vm.runtimeOutput?.result.widget?.nodeCount ?? 0) 节点 · \(vm.runtimeOutput?.canvasImages.count ?? 0) 画布"
                )
                ScritaMetricTile(
                    label: "REFRESH",
                    value: refreshSummary
                )
            }
            .padding(.horizontal, 12)

            ScritaSegmentedBar(
                items: inspectorSegments,
                selection: Binding(
                    get: { vm.inspectorTab },
                    set: { newTab in
                        vm.inspectorTab = newTab
                        if newTab == .sandbox { vm.refreshSandboxState() }
                    }
                ),
                accent: accent,
                height: 34
            )
            .padding(.horizontal, 12)

            switch vm.inspectorTab {
            case .console:
                consoleView
            case .network:
                RequestHistoryView(requests: vm.runtimeOutput?.requests ?? [])
            case .sandbox:
                sandboxView
            case .preflight:
                preflightView
            }
        }
    }

    // MARK: - Terminal Console Card

    private var consoleView: some View {
        let logs = (vm.runtimeOutput?.result.logs ?? []).filter { vm.logFilter == nil || $0.level == vm.logFilter }
        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterChip(title: "全部", level: nil)
                        ForEach(RuntimeLogLevel.allCases, id: \.self) { level in
                            filterChip(title: level.label, level: level)
                        }
                    }
                }

                Button {
                    vm.showLogsSheet = true
                } label: {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.caption.weight(.semibold))
                        .scritaIconCircle(size: 28, active: false, accent: accent)
                }
                .buttonStyle(.scritaPressable)
                .accessibilityLabel("全局日志")

                Button {
                    let text = logs.map { "[\($0.timestamp)] [\($0.level.label)] \($0.message)" }.joined(separator: "\n")
                    UIPasteboard.general.string = text
                    ScritaHaptics.success(enabled: store.settings.enableHaptics)
                    vm.flashStageToast("已复制控制台日志")
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption.weight(.semibold))
                        .scritaIconCircle(size: 28, active: false, accent: accent)
                }
                .buttonStyle(.scritaPressable)
                .accessibilityLabel("复制日志")

                Button {
                    vm.showRunSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .scritaIconCircle(size: 28, active: vm.preview.networkEnabled, accent: accent)
                }
                .buttonStyle(.scritaPressable)
                .accessibilityLabel("运行设置")
            }
            .padding(.horizontal, 12)

            if logs.isEmpty {
                ContentUnavailableView("暂无控制台输出", systemImage: "terminal")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(logs.enumerated()), id: \.element.id) { index, item in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(item.timestamp)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(ScritaTheme.inkTertiary(isDark: isDark))
                                Text(levelBadge(item.level))
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(logColor(item.level))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(logColor(item.level).opacity(0.13), in: Capsule())
                                Text(item.message)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(item.level == .error ? ScritaTheme.signalRed(isDark: isDark) : ScritaTheme.inkPrimary(isDark: isDark))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)

                            if index < logs.count - 1 {
                                Divider()
                                    .padding(.leading, 12)
                            }
                        }
                    }
                    .scritaCardSurface(cornerRadius: 16)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                }
            }
        }
    }

    // MARK: - Sandbox Explorer

    private var sandboxView: some View {
        VStack(spacing: 8) {
            HStack {
                Text("虚拟 FileManager 与 Keychain")
                    .font(.caption)
                    .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                Spacer()
                Button("刷新") { vm.refreshSandboxState() }
                    .font(.caption.weight(.semibold))
                Button("重置沙盒") { confirmReset = true }
                    .confirmationDialog("清除当前登录会话、文件和开关状态？", isPresented: $confirmReset, titleVisibility: .visible) {
                        Button("清除并离线预览", role: .destructive) { vm.resetSandbox() }
                        Button("取消", role: .cancel) {}
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(ScritaTheme.signalRed(isDark: isDark))
            }
            .padding(.horizontal, 16)

            if vm.sandboxFiles.isEmpty && vm.sandboxKV.isEmpty {
                ContentUnavailableView("沙盒为空", systemImage: "internaldrive", description: Text("交互组件写入本地状态后会在此实时显示。"))
            } else {
                List {
                    if !vm.sandboxFiles.isEmpty {
                        Section("FileManager (\(vm.sandboxFiles.count))") {
                            ForEach(vm.sandboxFiles.sorted(by: { $0.key < $1.key }), id: \.key) { path, content in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(path.split(separator: "/").last.map(String.init) ?? path)
                                        .font(.caption.monospaced().weight(.semibold))
                                        .foregroundStyle(accent)
                                    Text(content)
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(5)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                    }

                    if !vm.sandboxKV.isEmpty {
                        Section("Keychain KV (\(vm.sandboxKV.count))") {
                            ForEach(vm.sandboxKV.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                                HStack {
                                    Text(key)
                                        .font(.caption.monospaced().weight(.semibold))
                                    Spacer()
                                    Text(value)
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
    }

    // MARK: - Static & Lock-Screen Preflight

    private var preflightView: some View {
        let canFix = vm.diagnostics.contains(where: { $0.id == "no-inapp-preview" || $0.id == "drawctx-blurry" || $0.id == "complete-missing" })
        return List {
            if !vm.lockWarnings.isEmpty {
                Section {
                    Button { vm.draftLockFix() } label: {
                        Label("将锁屏优化建议填入对话框", systemImage: "text.bubble")
                    }
                    .disabled(vm.isGenerating)
                }
            }
            if canFix {
                Section {
                    Button {
                        vm.applyPreflightAutoFix()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "wand.and.stars")
                            Text("修复可自动处理的建议 · 0 Token")
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .center)
                        .background(accent, in: Capsule())
                    }
                    .buttonStyle(.scritaPressable)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
                }
            }

            Section("预检清单（\(vm.diagnostics.count) 项）") {
                ForEach(vm.diagnostics) { diag in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: iconName(for: diag.severity))
                            .foregroundStyle(iconColor(for: diag.severity))
                            .font(.subheadline)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(diag.title)
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                                if let line = diag.line {
                                    Button {
                                        vm.jumpToCodeLine(line)
                                    } label: {
                                        Text("L\(line) ↗")
                                            .font(.caption2.monospaced().weight(.semibold))
                                            .foregroundStyle(accent)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(accent.opacity(0.12), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Text(diag.suggestion)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private func filterChip(title: String, level: RuntimeLogLevel?) -> some View {
        let active = vm.logFilter == level
        return Button {
            vm.logFilter = level
        } label: {
            Text(title)
                .font(.caption.weight(active ? .semibold : .medium))
                .foregroundStyle(active ? ScritaTheme.inkOnPrimary(isDark: isDark) : ScritaTheme.inkPrimary(isDark: isDark))
                .padding(.horizontal, 11)
                .frame(height: 28, alignment: .center)
                .background(active ? ScritaTheme.inkPrimary(isDark: isDark) : ScritaTheme.cardBackground(isDark: isDark), in: Capsule())
                .overlay(Capsule().strokeBorder(active ? Color.clear : ScritaTheme.border(isDark: isDark), lineWidth: 0.75))
        }
        .buttonStyle(.scritaPressable)
    }

    private func levelBadge(_ level: RuntimeLogLevel) -> String {
        switch level {
        case .log: return "LOG"
        case .warn: return "WRN"
        case .net: return "NET"
        case .error: return "ERR"
        }
    }

    private func logColor(_ level: RuntimeLogLevel) -> Color {
        switch level {
        case .log: return ScritaTheme.signalGreen(isDark: isDark)
        case .warn: return ScritaTheme.signalAmber(isDark: isDark)
        case .net: return .cyan
        case .error: return ScritaTheme.signalRed(isDark: isDark)
        }
    }

    private func iconName(for sev: ScriptableDiagnosticSeverity) -> String {
        switch sev {
        case .error: return "xmark.octagon.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .pass: return "checkmark.circle.fill"
        }
    }

    private func iconColor(for sev: ScriptableDiagnosticSeverity) -> Color {
        switch sev {
        case .error: return ScritaTheme.signalRed(isDark: isDark)
        case .warning: return ScritaTheme.signalAmber(isDark: isDark)
        case .pass: return ScritaTheme.signalGreen(isDark: isDark)
        }
    }
}
