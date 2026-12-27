import SwiftUI
import UIKit
import ScritaCore

struct StudioInspectorPane: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var vm: StudioViewModel
    let accent: Color

    private var isDark: Bool { colorScheme == .dark }

    @State private var confirmReset = false

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(StudioViewModel.InspectorTab.allCases) { tab in
                        let active = vm.inspectorTab == tab
                        Button {
                            vm.inspectorTab = tab
                            if tab == .sandbox { vm.refreshSandboxState() }
                        } label: {
                            HStack(spacing: 4) {
                                Text(tab.rawValue)
                                if tab == .network, let count = vm.runtimeOutput?.requests.count, count > 0 {
                                    Text("\(count)").font(.caption2.monospacedDigit())
                                }
                                if tab == .preflight && vm.diagnosticIssueCount > 0 {
                                    Text("\(vm.diagnosticIssueCount)")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background((vm.hasDiagnosticError ? Color.red : Color.orange).opacity(active ? 0.25 : 0.16), in: Capsule())
                                }
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(active ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                            .padding(.horizontal, 8)
                            .frame(height: 28, alignment: .center)
                            .background(active ? accent.opacity(0.14) : ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 0)
            }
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
                .buttonStyle(.plain)
                .accessibilityLabel("全局日志")

                Button {
                    let text = logs.map { "[\($0.timestamp)] [\($0.level.label)] \($0.message)" }.joined(separator: "\n")
                    UIPasteboard.general.string = text
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption.weight(.semibold))
                        .scritaIconCircle(size: 28, active: false, accent: accent)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("复制日志")

                Button {
                    vm.showRunSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .scritaIconCircle(size: 28, active: vm.preview.networkEnabled, accent: accent)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("运行设置")
            }
            .padding(.horizontal, 12)

            if logs.isEmpty {
                ContentUnavailableView("暂无日志", systemImage: "terminal")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(logs) { item in
                    HStack(alignment: .top, spacing: 8) {
                        Text(item.timestamp)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                        Circle()
                            .fill(logColor(item.level))
                            .frame(width: 6, height: 6)
                            .padding(.top, 5)
                        Text(item.message)
                            .font(.caption.monospaced())
                            .foregroundStyle(item.level == .error ? Color.red : Color.primary)
                            .textSelection(.enabled)
                    }
                    .listRowBackground(Color(.secondarySystemGroupedBackground))
                }
                .listStyle(.insetGrouped)
            }
        }
    }

    private var sandboxView: some View {
        VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("虚拟 FileManager 与 Keychain")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let ms = vm.runtimeOutput?.result.widget?.refreshAfterTimestampMs {
                        Text("refreshAfter: \(Date(timeIntervalSince1970: ms / 1000).formatted(date: .omitted, time: .shortened))")
                            .font(.caption2.monospaced())
                            .foregroundStyle(accent)
                    }
                }
                Spacer()
                Button("刷新") { vm.refreshSandboxState() }
                    .font(.caption.weight(.semibold))
                Button("重置沙盒") { confirmReset = true }
                    .confirmationDialog("清除当前登录会话、文件和开关状态？", isPresented: $confirmReset, titleVisibility: .visible) {
                        Button("清除并离线预览", role: .destructive) { vm.resetSandbox() }
                        Button("取消", role: .cancel) {}
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.red)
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
            }
        }
    }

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
                        .frame(maxWidth: .infinity, minHeight: 34, alignment: .center)
                    }
                    .scritaPrimaryButton(tint: accent)
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                }
            }

            Section("预检（\(vm.diagnostics.count) 项）") {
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
                                if let line = diag.line {
                                    Text("L\(line)")
                                        .font(.caption2.monospaced().weight(.semibold))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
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
    }

    private func filterChip(title: String, level: RuntimeLogLevel?) -> some View {
        let active = vm.logFilter == level
        return Button {
            vm.logFilter = level
        } label: {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(active ? ScritaTheme.inkOnPrimary(isDark: isDark) : ScritaTheme.inkPrimary(isDark: isDark))
                .padding(.horizontal, 11)
                .frame(height: 28, alignment: .center)
                .background(active ? ScritaTheme.inkPrimary(isDark: isDark) : ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func logColor(_ level: RuntimeLogLevel) -> Color {
        switch level {
        case .log: return .green
        case .warn: return .orange
        case .net: return .cyan
        case .error: return .red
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
        case .error: return .red
        case .warning: return .orange
        case .pass: return .green
        }
    }
}
