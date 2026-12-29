import SwiftUI
import ScritaCore

struct ProviderDetailView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let providerId: UUID

    @State private var draftProvider: AIProvider
    @State private var apiKeyInput = ""
    @State private var revealKey = false
    @State private var modelQuery = ""
    @State private var showVisibleOnly = false
    @State private var manualModelId = ""
    @State private var isTesting = false
    @State private var isFetching = false
    @State private var statusMessage: String?
    @State private var statusIsError = false
    @State private var maskedKeyPlaceholder: String

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }

    init(provider: AIProvider) {
        self.providerId = provider.id
        self._draftProvider = State(initialValue: provider)
        self._maskedKeyPlaceholder = State(initialValue: KeychainStore.maskedKey(for: provider.id))
    }

    var body: some View {
        Form {
            Section("连接") {
                TextField("名称", text: $draftProvider.name)
                TextField("Base URL", text: $draftProvider.baseURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .font(.subheadline.monospaced())

                HStack(spacing: 8) {
                    if revealKey {
                        TextField(maskedKeyPlaceholder, text: $apiKeyInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.subheadline.monospaced())
                    } else {
                        SecureField(maskedKeyPlaceholder, text: $apiKeyInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.subheadline.monospaced())
                    }
                    Button {
                        revealKey.toggle()
                    } label: {
                        Image(systemName: revealKey ? "eye.slash" : "eye")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(revealKey ? "隐藏 Key" : "显示 Key")
                }
            }

            Section {
                let isDark = colorScheme == .dark
                HStack(spacing: 10) {
                    Button {
                        Task { await runTest() }
                    } label: {
                        HStack(spacing: 6) {
                            if isTesting { ProgressView().controlSize(.small) }
                            Text(isTesting ? "测速中…" : "测试连通")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                        .frame(maxWidth: .infinity, minHeight: 38, alignment: .center)
                        .background(ScritaTheme.cardBackground(isDark: isDark), in: Capsule())
                        .overlay(Capsule().strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75))
                    }
                    .buttonStyle(.scritaPressable)
                    .disabled(isTesting || draftProvider.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button {
                        Task { await fetchModels() }
                    } label: {
                        HStack(spacing: 6) {
                            if isFetching {
                                ProgressView().controlSize(.small).tint(.white)
                            }
                            Text(isFetching ? "拉取中…" : "拉取模型")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 38, alignment: .center)
                        .background(accent, in: Capsule())
                    }
                    .buttonStyle(.scritaPressable)
                    .disabled(isFetching || draftProvider.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .listRowBackground(Color.clear)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(statusIsError ? Color.red : Color.secondary)
                }
            }

            Section {
                if draftProvider.models.isEmpty {
                    Text("尚未拉取模型，点击上方「拉取模型」或手动添加。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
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
                HStack {
                    Text("模型可见性")
                    Spacer()
                    if !draftProvider.models.isEmpty {
                        Text("\(draftProvider.visibleModels.count) / \(draftProvider.models.count)")
                            .font(.caption.monospaced())
                    }
                }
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
        .scrollContentBackground(.hidden)
        .background(ScritaTheme.canvasBackground(isDark: colorScheme == .dark))
        .navigationTitle(draftProvider.name.isEmpty ? "服务商" : draftProvider.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") {
                    persistChanges()
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
    }

    private func resolvedKey() -> String {
        let cleanedInput = AIKeySanitizer.cleanKey(apiKeyInput)
        return cleanedInput.isEmpty ? KeychainStore.load(for: providerId) : cleanedInput
    }

    private func persistChanges() {
        let cleanedInput = AIKeySanitizer.cleanKey(apiKeyInput)
        draftProvider.baseURL = OpenAICompatibleClient.normalizeBaseURL(draftProvider.baseURL)
        store.updateProvider(draftProvider, apiKey: cleanedInput.isEmpty ? nil : cleanedInput)
        if !cleanedInput.isEmpty {
            apiKeyInput = ""
            maskedKeyPlaceholder = KeychainStore.maskedKey(for: providerId)
        }
    }

    private func runTest() async {
        isTesting = true
        statusMessage = nil
        statusIsError = false
        let key = resolvedKey()
        let base = OpenAICompatibleClient.normalizeBaseURL(draftProvider.baseURL)
        do {
            let ms = try await OpenAICompatibleClient.testConnection(
                baseURL: base,
                apiKey: key,
                onLog: { level, title, detail in
                    AppLogger.log(category: .ai, level: level, title: title, detail: detail)
                }
            )
            draftProvider.lastLatencyMs = ms
            persistChanges()
            statusMessage = "连通正常 · \(ms)ms（已自动保存）"
        } catch {
            statusIsError = true
            statusMessage = error.localizedDescription
        }
        isTesting = false
    }

    private func fetchModels() async {
        isFetching = true
        statusMessage = nil
        statusIsError = false
        let key = resolvedKey()
        let base = OpenAICompatibleClient.normalizeBaseURL(draftProvider.baseURL)
        do {
            let remote = try await OpenAICompatibleClient.fetchModels(
                baseURL: base,
                apiKey: key,
                onLog: { level, title, detail in
                    AppLogger.log(category: .ai, level: level, title: title, detail: detail)
                }
            )
            var existingMap = Dictionary(uniqueKeysWithValues: draftProvider.models.map { ($0.id, $0) })
            var added = 0
            for item in remote {
                if existingMap[item.id] == nil {
                    existingMap[item.id] = item
                    draftProvider.models.append(item)
                    added += 1
                }
            }
            persistChanges()
            statusMessage = "已拉取 \(remote.count) 个（新增 \(added)，已自动保存）"
        } catch {
            statusIsError = true
            statusMessage = error.localizedDescription
        }
        isFetching = false
    }
}
