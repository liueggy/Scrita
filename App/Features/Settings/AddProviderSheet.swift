import SwiftUI
import ScritaCore

struct AddProviderSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var name = ""
    @State private var baseURL = ""
    @State private var apiKey = ""
    @State private var revealKey = false
    @State private var models: [AIModelItem] = []
    @State private var manualModelId = ""
    @State private var isFetching = false
    @State private var statusMessage: String?
    @State private var statusIsError = false

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }

    var body: some View {
        NavigationStack {
            Form {
                Section("快速预设") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(AIProviderPreset.catalog) { preset in
                                let selected = baseURL == preset.baseURL
                                Button {
                                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                    name = preset.name
                                    baseURL = preset.baseURL
                                    models = []
                                    statusMessage = nil
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(preset.name)
                                            .font(.caption.weight(.semibold))
                                        Text(preset.regionTag)
                                            .font(.system(size: 9, weight: .medium))
                                            .opacity(0.75)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .foregroundStyle(selected ? .white : .primary)
                                    .background(selected ? AnyShapeStyle(accent) : AnyShapeStyle(Color(.tertiarySystemFill)), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section("连接") {
                    TextField("名称（如 DeepSeek）", text: $name)
                    TextField("https://api.deepseek.com/v1", text: $baseURL)
                        .font(.subheadline.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    HStack(spacing: 8) {
                        if revealKey {
                            TextField("API Key", text: $apiKey)
                                .font(.subheadline.monospaced())
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("API Key", text: $apiKey)
                                .font(.subheadline.monospaced())
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        Button {
                            revealKey.toggle()
                        } label: {
                            Image(systemName: revealKey ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Section {
                    Button {
                        Task { await fetchModels() }
                    } label: {
                        HStack(spacing: 6) {
                            if isFetching {
                                ProgressView().controlSize(.small).tint(.white)
                            }
                            Text(isFetching ? "拉取中…" : "拉取模型列表")
                                .font(.subheadline.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 34, alignment: .center)
                    }
                    .scritaPrimaryButton(tint: accent)
                    .disabled(isFetching || baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))

                    if let statusMessage {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(statusIsError ? Color.red : Color.secondary)
                    }
                }

                Section {
                    if models.isEmpty {
                        Text("尚未拉取模型，不会填入占位模型。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach($models) { $model in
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
                            guard !id.isEmpty, !models.contains(where: { $0.id == id }) else { return }
                            models.insert(AIModelItem(id: id, isVisible: true), at: 0)
                            manualModelId = ""
                        }
                        .disabled(manualModelId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                } header: {
                    HStack {
                        Text("模型可见性")
                        Spacer()
                        if !models.isEmpty {
                            Text("\(models.filter(\.isVisible).count) / \(models.count)")
                                .font(.caption.monospaced())
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ScritaTheme.canvasBackground(isDark: colorScheme == .dark))
            .navigationTitle("添加服务商")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") { saveProvider() }
                        .fontWeight(.semibold)
                        .disabled(baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func fetchModels() async {
        isFetching = true
        statusMessage = nil
        statusIsError = false
        let cleanKey = AIKeySanitizer.cleanKey(apiKey)
        do {
            let remote = try await OpenAICompatibleClient.fetchModels(
                baseURL: baseURL,
                apiKey: cleanKey,
                onLog: { level, title, detail in
                    AppLogger.log(category: .ai, level: level, title: title, detail: detail)
                }
            )
            models = remote
            statusMessage = "已拉取 \(remote.count) 个模型"
        } catch {
            statusIsError = true
            statusMessage = error.localizedDescription
        }
        isFetching = false
    }

    private func saveProvider() {
        let finalBase = OpenAICompatibleClient.normalizeBaseURL(baseURL)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackName = finalBase
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
            .split(separator: "/")
            .first.map(String.init) ?? "Custom"
        let provider = AIProvider(
            name: trimmedName.isEmpty ? fallbackName : trimmedName,
            baseURL: finalBase,
            models: models
        )
        store.addProvider(provider, apiKey: AIKeySanitizer.cleanKey(apiKey))
        dismiss()
    }
}
