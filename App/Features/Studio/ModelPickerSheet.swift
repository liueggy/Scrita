import SwiftUI
import ScritaCore

struct ModelPickerSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let connectionHint: String?
    @State private var query = ""

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var groupedProviders: [(provider: AIProvider, models: [AIModelItem])] {
        let q = term.lowercased()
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

    private var chatModels: [AIModelItem] {
        guard let account = store.chatGPT.active, account.enabled else { return [] }
        return account.models.filter {
            term.isEmpty || $0.label.localizedCaseInsensitiveContains(term)
                || $0.id.localizedCaseInsensitiveContains(term)
                || "ChatGPT".localizedCaseInsensitiveContains(term)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        ChatGPTAccountsView()
                    } label: {
                        HStack(spacing: 10) {
                            ScritaIconBadge(symbol: "person.crop.circle", tint: accent, size: 26)
                            Text("ChatGPT")
                            Spacer()
                            Text(store.chatGPT.connectionLabel)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("models.chatgpt")
                    NavigationLink {
                        ProvidersSettingsView()
                    } label: {
                        HStack(spacing: 10) {
                            ScritaIconBadge(symbol: "cpu", tint: accent, size: 26)
                            Text("AI 服务商")
                            Spacer()
                            Text("模型与密钥").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("models.providers")
                } header: {
                    Text("连接方式")
                } footer: {
                    if let connectionHint {
                        Text(connectionHint).accessibilityIdentifier("models.draftKept")
                    } else if store.activeProviderAndModel == nil {
                        Text("登录 ChatGPT 或添加服务商后，即可在这里选择模型。")
                    }
                }

                if term.isEmpty {
                    Section("生成偏好") {
                        Picker("思考程度", selection: Binding(
                            get: { store.settings.reasoningEffort },
                            set: { store.settings.reasoningEffort = $0; store.persistLocalSettings() }
                        )) {
                            ForEach(ReasoningEffort.allCases) { effort in
                                Text(effort.menuTitle).tag(effort)
                            }
                        }
                        PreferenceToggle(.saver)
                        NavigationLink("生成与提示词") { GenerationSettingsView() }
                    }
                }

                if let account = store.chatGPT.active, account.enabled, !chatModels.isEmpty {
                    Section("ChatGPT") {
                        ForEach(chatModels) { model in
                            Button {
                                store.chatGPT.selectModel(model.id)
                                dismiss()
                            } label: {
                                HStack {
                                    Text(model.label)
                                    Spacer()
                                    if model.id == account.selectedModel { Image(systemName: "checkmark") }
                                }
                            }
                        }
                        Link("管理用量", destination: ChatGPTAuthorization.usage)
                    }
                }
                if groupedProviders.isEmpty && !term.isEmpty && chatModels.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    ForEach(groupedProviders, id: \.provider.id) { group in
                        Section(group.provider.name) {
                            ForEach(group.models) { model in
                                let isActive = store.chatGPT.active == nil && store.activeSelection?.providerId == group.provider.id &&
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
                                                .background(ScritaTheme.subtleFill(isDark: colorScheme == .dark), in: Capsule())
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

            }
            .scrollContentBackground(.hidden)
            .background(ScritaTheme.canvasBackground(isDark: colorScheme == .dark))
            .navigationTitle("选择模型")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "搜索模型")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }.accessibilityIdentifier("models.done")
                }
            }
        }
        .presentationDetents([.large])
    }
}
