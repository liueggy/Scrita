import SwiftUI
import ScritaCore

struct AddProviderSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var name = ""
    @State private var baseURL = "https://api.openai.com/v1"
    @State private var apiKey = ""
    @State private var models: [AIModelItem] = []
    @State private var manualModelId = ""
    @State private var isFetching = false
    @State private var statusMessage: String?

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名称", text: $name)
                    TextField("Base URL", text: $baseURL)
                        .font(.subheadline.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    SecureField("API Key", text: $apiKey)
                        .font(.subheadline.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section {
                    Button {
                        Task { await fetchModels() }
                    } label: {
                        HStack {
                            if isFetching { ProgressView().controlSize(.small) }
                            Label(isFetching ? "拉取中" : "拉取模型列表", systemImage: "arrow.clockwise")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .scritaPrimaryButton(tint: accent)
                    .disabled(isFetching || baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if let statusMessage {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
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
                        Text("\(models.filter(\.isVisible).count) / \(models.count)")
                            .font(.caption.monospaced())
                    }
                }
            }
            .navigationTitle("添加服务商")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") { saveProvider() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func fetchModels() async {
        isFetching = true
        statusMessage = nil
        do {
            let remote = try await OpenAICompatibleClient.fetchModels(baseURL: baseURL, apiKey: apiKey)
            models = remote
            statusMessage = "已拉取 \(remote.count) 个模型"
        } catch {
            statusMessage = error.localizedDescription
        }
        isFetching = false
    }

    private func saveProvider() {
        let finalBase = OpenAICompatibleClient.normalizeBaseURL(baseURL)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackName = finalBase.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: "").split(separator: "/").first.map(String.init) ?? "Custom"
        let provider = AIProvider(
            name: trimmedName.isEmpty ? fallbackName : trimmedName,
            baseURL: finalBase,
            models: models.isEmpty ? [AIModelItem(id: "gpt-4.1-mini", isVisible: true)] : models
        )
        store.addProvider(provider, apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
        dismiss()
    }
}
