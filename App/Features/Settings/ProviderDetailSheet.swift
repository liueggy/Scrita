import SwiftUI
import ScritaCore

struct ProviderDetailSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let providerId: UUID

    @State private var draftProvider: AIProvider
    @State private var apiKeyInput = ""
    @State private var modelQuery = ""
    @State private var showVisibleOnly = false
    @State private var manualModelId = ""
    @State private var isTesting = false
    @State private var isFetching = false
    @State private var statusMessage: String?

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }

    init(provider: AIProvider) {
        self.providerId = provider.id
        self._draftProvider = State(initialValue: provider)
    }

    private var filteredModels: [AIModelItem] {
        let q = modelQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return draftProvider.models.filter { m in
            (!showVisibleOnly || m.isVisible) &&
            (q.isEmpty || m.label.lowercased().contains(q) || m.id.lowercased().contains(q))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("连接") {
                    TextField("名称", text: $draftProvider.name)
                    TextField("Base URL", text: $draftProvider.baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.subheadline.monospaced())
                    SecureField(KeychainStore.maskedKey(for: providerId), text: $apiKeyInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.subheadline.monospaced())
                }

                Section {
                    HStack(spacing: 10) {
                        Button {
                            Task { await runTest() }
                        } label: {
                            HStack {
                                if isTesting { ProgressView().controlSize(.small) }
                                Text(isTesting ? "测速中" : "测试连通")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .scritaSecondaryButton()
                        .disabled(isTesting)

                        Button {
                            Task { await fetchModels() }
                        } label: {
                            HStack {
                                if isFetching { ProgressView().controlSize(.small) }
                                Label(isFetching ? "拉取中" : "拉取模型", systemImage: "arrow.clockwise")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .scritaPrimaryButton(tint: accent)
                        .disabled(isFetching)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

                    if let statusMessage {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Picker("筛选", selection: $showVisibleOnly) {
                        Text("全部 \(draftProvider.models.count)").tag(false)
                        Text("可见 \(draftProvider.visibleModels.count)").tag(true)
                    }
                    .pickerStyle(.segmented)

                    TextField("筛选模型", text: $modelQuery)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    ForEach($draftProvider.models) { $model in
                        let q = modelQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        let match = (!showVisibleOnly || model.isVisible) &&
                            (q.isEmpty || model.label.lowercased().contains(q) || model.id.lowercased().contains(q))
                        if match {
                            Toggle(isOn: $model.isVisible) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(model.label)
                                            .font(.subheadline.weight(.medium))
                                        if model.supportsVision {
                                            Text("视觉")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(Color(.tertiarySystemFill), in: Capsule())
                                        }
                                    }
                                    Text(model.id)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }

                    HStack {
                        TextField("手动添加模型 ID", text: $manualModelId)
                            .font(.subheadline.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("添加") {
                            let id = manualModelId.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !id.isEmpty, !draftProvider.models.contains(where: { $0.id == id }) else { return }
                            draftProvider.models.insert(AIModelItem(id: id, isVisible: true), at: 0)
                            manualModelId = ""
                        }
                        .disabled(manualModelId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                } header: {
                    Text("模型可见性")
                }

                if store.providers.count > 1 {
                    Section {
                        Button("删除服务商", role: .destructive) {
                            store.deleteProvider(id: providerId)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(draftProvider.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        store.updateProvider(draftProvider, apiKey: apiKeyInput.isEmpty ? nil : apiKeyInput)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func resolvedKey() -> String {
        let trimmed = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? KeychainStore.load(for: providerId) : trimmed
    }

    private func runTest() async {
        isTesting = true
        statusMessage = nil
        do {
            let ms = try await OpenAICompatibleClient.testConnection(baseURL: draftProvider.baseURL, apiKey: resolvedKey())
            draftProvider.lastLatencyMs = ms
            statusMessage = "连通正常 · \(ms)ms"
        } catch {
            statusMessage = error.localizedDescription
        }
        isTesting = false
    }

    private func fetchModels() async {
        isFetching = true
        statusMessage = nil
        do {
            let remote = try await OpenAICompatibleClient.fetchModels(baseURL: draftProvider.baseURL, apiKey: resolvedKey())
            var existingMap = Dictionary(uniqueKeysWithValues: draftProvider.models.map { ($0.id, $0) })
            var added = 0
            for item in remote {
                if existingMap[item.id] == nil {
                    existingMap[item.id] = item
                    draftProvider.models.append(item)
                    added += 1
                }
            }
            statusMessage = "已拉取 \(remote.count) 个（新增 \(added)）"
        } catch {
            statusMessage = error.localizedDescription
        }
        isFetching = false
    }
}
