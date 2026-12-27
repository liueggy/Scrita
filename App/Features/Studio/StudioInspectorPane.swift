import SwiftUI
import UIKit
import ScritaCore

struct StudioInspectorPane: View {
    @Bindable var vm: StudioViewModel
    let accent: Color

    enum InspectorTab: String, CaseIterable, Identifiable {
        case console = "控制台"
        case sandbox = "沙盒"
        case preflight = "预检"
        var id: String { rawValue }
    }

    @State private var inspectorTab: InspectorTab = .console

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(InspectorTab.allCases) { tab in
                        let active = inspectorTab == tab
                        Button {
                            inspectorTab = tab
                            if tab == .sandbox { vm.refreshSandboxState() }
                        } label: {
                            HStack(spacing: 4) {
                                Text(tab.rawValue)
                                if tab == .preflight && vm.diagnosticIssueCount > 0 {
                                    Text("\(vm.diagnosticIssueCount)")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background((vm.hasDiagnosticError ? Color.red : Color.orange).opacity(active ? 0.25 : 0.16), in: Capsule())
                                }
                            }
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .foregroundStyle(active ? accent : .secondary)
                            .background(active ? accent.opacity(0.14) : Color(.tertiarySystemFill), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer()
                if let result = vm.runtimeOutput?.result {
                    Text("\(result.durationMs)ms · \(result.widget?.nodeCount ?? 0) 节点")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)

            switch inspectorTab {
            case .console:
                consoleView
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
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                }
                .accessibilityLabel("全局日志")

                Button {
                    let text = logs.map { "[\($0.timestamp)] [\($0.level.label)] \($0.message)" }.joined(separator: "\n")
                    UIPasteboard.general.string = text
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                }
                .accessibilityLabel("复制日志")

                Button("模拟报错") {
                    Task { await vm.simulateError() }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.red)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.red.opacity(0.12), in: Capsule())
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
                Text("虚拟 FileManager 与 Keychain")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("刷新") { vm.refreshSandboxState() }
                    .font(.caption.weight(.semibold))
                Button("重置沙盒") { vm.resetSandbox() }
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
        List {
            if vm.diagnostics.contains(where: { $0.id == "no-inapp-preview" }) {
                Section {
                    Button {
                        vm.applyPreflightAutoFix()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "wand.and.stars")
                            Text("一键补全 Scriptable 应用内预览分支")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity, minHeight: 22, alignment: .center)
                    }
                    .scritaPrimaryButton(tint: accent)
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                }
            }

            Section("静态预检（\(vm.diagnostics.count) 项）") {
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
                                        .background(Color(.tertiarySystemFill), in: Capsule())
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
        return Button(title) { vm.logFilter = level }
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(active ? .white : .secondary)
            .background(active ? AnyShapeStyle(accent) : AnyShapeStyle(Color(.tertiarySystemFill)), in: Capsule())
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
