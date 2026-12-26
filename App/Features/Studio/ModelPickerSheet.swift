import SwiftUI
import ScritaCore

struct ModelPickerSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var onManageProviders: () -> Void
    @State private var query = ""

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }

    private var groupedProviders: [(provider: AIProvider, models: [AIModelItem])] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.providers.compactMap { provider in
            let matches = provider.visibleModels.filter { model in
                q.isEmpty ||
                model.label.lowercased().contains(q) ||
                model.id.lowercased().contains(q) ||
                provider.name.lowercased().contains(q)
            }
            return matches.isEmpty ? nil : (provider, matches)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if groupedProviders.isEmpty {
                    ContentUnavailableView("暂无可见模型", systemImage: "cpu")
                } else {
                    ForEach(groupedProviders, id: \.provider.id) { group in
                        Section(group.provider.name) {
                            ForEach(group.models) { model in
                                let isActive = store.activeSelection?.providerId == group.provider.id &&
                                    store.activeSelection?.modelId == model.id
                                Button {
                                    store.selectModel(providerId: group.provider.id, modelId: model.id)
                                    dismiss()
                                } label: {
                                    HStack {
                                        Text(model.label)
                                            .font(.body)
                                            .foregroundStyle(isActive ? accent : .primary)
                                        if model.supportsVision {
                                            Text("视觉")
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(.secondary)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color(.tertiarySystemFill), in: Capsule())
                                        }
                                        Spacer()
                                        if isActive {
                                            Image(systemName: "checkmark")
                                                .fontWeight(.semibold)
                                                .foregroundStyle(accent)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Section {
                    Button {
                        dismiss()
                        onManageProviders()
                    } label: {
                        HStack {
                            Text("管理服务商与模型")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .navigationTitle("选择模型")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "搜索模型")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
