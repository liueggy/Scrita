import SwiftUI
import ScritaCore

struct VersionHistorySheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let project: WidgetProject
    let onRestore: (WidgetSnapshot) -> Void
    var onSaveSnapshot: ((String) -> Void)? = nil

    @State private var noteDraft = ""
    @State private var diffTarget: WidgetSnapshot?

    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }
    private var sortedVersions: [WidgetSnapshot] {
        project.versions.sorted { $0.version > $1.version }
    }

    var body: some View {
        NavigationStack {
            List {
                if let onSaveSnapshot {
                    Section("保存快照") {
                        HStack(spacing: 8) {
                            TextField("版本备注（可选）", text: $noteDraft)
                                .font(.subheadline)
                            Button {
                                onSaveSnapshot(noteDraft)
                                noteDraft = ""
                            } label: {
                                Text("保存")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 13)
                                    .frame(height: 28)
                                    .background(accent, in: Capsule())
                            }
                            .buttonStyle(.scritaPressable(scale: 0.95))
                        }
                    }
                }

                Section("版本记录（\(sortedVersions.count)）") {
                    ForEach(sortedVersions) { snap in
                        let isCurrent = snap.version == project.currentVersion
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text("v\(snap.version)")
                                        .font(.caption.monospaced().weight(.semibold))
                                        .foregroundStyle(accent)
                                    Text(snap.source.rawValue)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                                }
                                Text(snap.note)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                Text(snap.createdAt, style: .relative)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()

                            if !isCurrent {
                                HStack(spacing: 6) {
                                    Button {
                                        diffTarget = snap
                                    } label: {
                                        Text("对比")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                            .padding(.horizontal, 11)
                                            .frame(height: 28)
                                            .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                                    }
                                    .buttonStyle(.scritaPressable(scale: 0.95))

                                    Button {
                                        onRestore(snap)
                                        dismiss()
                                    } label: {
                                        Text("恢复")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(accent)
                                            .padding(.horizontal, 11)
                                            .frame(height: 28)
                                            .background(accent.opacity(0.12), in: Capsule())
                                    }
                                    .buttonStyle(.scritaPressable(scale: 0.95))
                                }
                            } else {
                                Text("当前")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(accent)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 3)
                                    .background(accent.opacity(0.11), in: Capsule())
                            }
                        }
                        .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ScritaTheme.canvasBackground(isDark: isDark))
            .navigationTitle("版本历史")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .sheet(item: $diffTarget) { snap in
                CodeDiffSheet(
                    title: "v\(snap.version) → 当前代码",
                    oldCode: snap.code,
                    newCode: project.code,
                    accent: accent
                )
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct CodeDiffSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let oldCode: String
    let newCode: String
    let accent: Color

    private var isDark: Bool { colorScheme == .dark }

    private var diffLines: [DiffLine] {
        CodeDiffEngine.computeLineDiff(oldCode: oldCode, newCode: newCode)
    }

    private var stats: (added: Int, removed: Int) {
        let added = diffLines.filter { $0.kind == .added }.count
        let removed = diffLines.filter { $0.kind == .removed }.count
        return (added, removed)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text("+\(stats.added)")
                        .font(.caption.monospaced().weight(.bold))
                        .foregroundStyle(ScritaTheme.signalGreen(isDark: isDark))
                    Text("-\(stats.removed)")
                        .font(.caption.monospaced().weight(.bold))
                        .foregroundStyle(ScritaTheme.signalRed(isDark: isDark))
                    Spacer()
                    Text("\(diffLines.count) 行")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(ScritaTheme.elevatedCanvas(isDark: isDark))

                Divider()

                ScrollView([.vertical, .horizontal]) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(diffLines) { line in
                            HStack(spacing: 8) {
                                Text(prefix(for: line.kind))
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(color(for: line.kind))
                                    .frame(width: 12)
                                Text(line.lineNumber.map { String(format: "%3d", $0) } ?? "   ")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                Text(line.text.isEmpty ? " " : line.text)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(line.kind == .unchanged ? ScritaTheme.inkPrimary(isDark: isDark).opacity(0.78) : color(for: line.kind))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(bg(for: line.kind))
                        }
                    }
                    .padding(.vertical, 8)
                }
                .background(ScritaTheme.cardBackground(isDark: isDark))
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func prefix(for kind: DiffLineKind) -> String {
        switch kind {
        case .added: return "+"
        case .removed: return "-"
        case .unchanged: return " "
        }
    }

    private func color(for kind: DiffLineKind) -> Color {
        switch kind {
        case .added: return .green
        case .removed: return .red
        case .unchanged: return .primary
        }
    }

    private func bg(for kind: DiffLineKind) -> Color {
        switch kind {
        case .added: return Color.green.opacity(0.12)
        case .removed: return Color.red.opacity(0.12)
        case .unchanged: return Color.clear
        }
    }
}
