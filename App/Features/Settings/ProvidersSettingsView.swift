import SwiftUI
import ScritaCore

struct ProvidersSettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @State private var showAddProvider = false

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }

    var body: some View {
        List {
            Section {
                ForEach(store.providers) { provider in
                    let hasKey = KeychainStore.hasKey(for: provider.id)
                    NavigationLink {
                        ProviderDetailView(provider: provider)
                    } label: {
                        HStack(spacing: 12) {
                            ScritaIconBadge(
                                symbol: "cpu",
                                tint: hasKey ? accent : ScritaTheme.inkSecondary(isDark: colorScheme == .dark),
                                size: 30
                            )

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(provider.name)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(hasKey ? "已配 Key" : "未配 Key")
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(hasKey ? Color.green : Color.secondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background((hasKey ? Color.green : Color.gray).opacity(0.14), in: Capsule())
                                }
                                Text(provider.hostLabel)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 2) {
                                Text(provider.models.isEmpty ? "未拉取" : "\(provider.visibleModels.count) 可见")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(provider.models.isEmpty ? .tertiary : .secondary)
                                if let ms = provider.lastLatencyMs {
                                    Text("\(ms)ms")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.green)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] }
                }
                .onDelete { offsets in
                    guard store.providers.count > 1 else { return }
                    let ids = offsets.map { store.providers[$0].id }
                    for id in ids where store.providers.count > 1 {
                        store.deleteProvider(id: id)
                    }
                }
            } footer: {
                Text("添加或打开服务商后，填入 API Key 并点击「拉取模型」，仅勾选可见的模型会出现在对话选择器中。")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(ScritaTheme.canvasBackground(isDark: colorScheme == .dark))
        .navigationTitle("AI 服务商")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAddProvider = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("添加服务商")
            }
        }
        .sheet(isPresented: $showAddProvider) {
            AddProviderSheet()
        }
    }
}
