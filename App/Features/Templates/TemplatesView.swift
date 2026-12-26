import SwiftUI
import ScritaCore

struct TemplatesView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedCategory = "全部"
    @State private var navigationPath: [UUID] = []

    private let categories = ["全部", "图表", "桌面", "锁屏", "数据"]
    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }

    private var filteredTemplates: [WidgetProject] {
        let all = WidgetTemplates.starterProjects
        if selectedCategory == "全部" { return all }
        return all.filter { $0.category == selectedCategory }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(categories, id: \.self) { category in
                                Button {
                                    selectedCategory = category
                                } label: {
                                    Text(category)
                                        .font(.caption.weight(.medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .foregroundStyle(selectedCategory == category ? .white : .primary)
                                        .background(
                                            selectedCategory == category ? AnyShapeStyle(accent) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
                                            in: Capsule()
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    VStack(spacing: 10) {
                        ForEach(filteredTemplates) { template in
                            HStack(spacing: 12) {
                                Image(systemName: iconName(for: template.category))
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(accent)
                                    .frame(width: 42, height: 42)
                                    .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(template.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("\(template.category) · \(template.supportedFamilies.map(\.shortLabel).joined(separator: " "))")
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()

                                Button("使用") {
                                    let cloned = store.cloneTemplate(template)
                                    navigationPath.append(cloned.id)
                                }
                                .font(.caption.weight(.semibold))
                                .scritaPrimaryButton(tint: accent)
                                .controlSize(.small)
                            }
                            .padding(12)
                            .scritaCardSurface(cornerRadius: 18)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("模板")
            .navigationDestination(for: UUID.self) { id in
                StudioView(projectId: id)
            }
        }
    }

    private func iconName(for category: String) -> String {
        switch category {
        case "图表": return "chart.xyaxis.line"
        case "锁屏": return "lock.circle"
        case "数据": return "globe"
        default: return "square.grid.2x2"
        }
    }
}
