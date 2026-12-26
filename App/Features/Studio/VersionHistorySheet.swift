import SwiftUI
import ScritaCore

struct VersionHistorySheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let project: WidgetProject
    let onRestore: (WidgetSnapshot) -> Void

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }
    private var sortedVersions: [WidgetSnapshot] {
        project.versions.sorted { $0.version > $1.version }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(sortedVersions) { snap in
                    let isCurrent = snap.version == project.currentVersion
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text("v\(snap.version)")
                                    .font(.caption.monospaced().weight(.semibold))
                                    .foregroundStyle(accent)
                                Text(snap.source.rawValue)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Text(snap.note)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                        }
                        Spacer()
                        if isCurrent {
                            Text("当前")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(accent)
                        } else {
                            Button("恢复") {
                                onRestore(snap)
                                dismiss()
                            }
                            .font(.caption.weight(.medium))
                            .scritaSecondaryButton()
                            .controlSize(.small)
                        }
                    }
                }
            }
            .navigationTitle("版本历史")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
