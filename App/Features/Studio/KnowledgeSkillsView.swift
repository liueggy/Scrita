import SwiftUI
import UniformTypeIdentifiers
import ScritaCore

struct KnowledgeSkillsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    var presented = false
    @Environment(\.dismiss) private var dismiss

    @State private var filterKind: KnowledgeKind? = nil
    @State private var editingItem: KnowledgeItem?
    @State private var showFileImporter = false
    @State private var notice: String?

    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    private var filteredItems: [KnowledgeItem] {
        store.settings.knowledgeItems.filter { filterKind == nil || $0.kind == filterKind }
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 8) {
                    filterChip("全部", kind: nil)
                    filterChip("Skills", kind: .skill)
                    filterChip("知识库", kind: .document)
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .listRowBackground(Color.clear)
            }

            Section {
                if filteredItems.isEmpty {
                    Text("暂无条目。点击右上角 + 添加 Skill 或导入本地参考文档。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(filteredItems) { item in
                        HStack(alignment: .top, spacing: 10) {
                            Toggle(isOn: binding(for: item.id)) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(item.title)
                                            .font(.subheadline.weight(.semibold))
                                        Text(item.kind.label)
                                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                            .foregroundStyle(item.kind == .skill ? accent : ScritaTheme.inkSecondary(isDark: isDark))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(
                                                (item.kind == .skill ? accent : ScritaTheme.inkSecondary(isDark: isDark)).opacity(0.12),
                                                in: Capsule()
                                            )
                                    }
                                    Text(item.content)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }
                            .tint(accent)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            editingItem = item
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                store.settings.knowledgeItems.removeAll { $0.id == item.id }
                                store.persistLocalSettings()
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                        .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] }
                    }
                }
            } header: {
                Text("已启用 \(store.settings.knowledgeItems.filter(\.isEnabled).count) 项")
            } footer: {
                Text("Skill 会在对话时精简注入；知识库文档仅按关键词命中 Top 片段（≤ 1,400 字），兼顾准确度与省 Token。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(ScritaTheme.canvasBackground(isDark: isDark))
        .navigationTitle("Skills 与知识库")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if presented {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showFileImporter = true
                } label: {
                    Image(systemName: "doc.badge.plus")
                }
                .accessibilityLabel("导入文档")

                Button {
                    editingItem = KnowledgeItem(
                        title: "",
                        content: "",
                        kind: filterKind ?? .skill,
                        isEnabled: true
                    )
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("新建条目")
            }
        }
        .sheet(item: $editingItem) { item in
            KnowledgeItemEditorSheet(item: item) { saved in
                if let idx = store.settings.knowledgeItems.firstIndex(where: { $0.id == saved.id }) {
                    store.settings.knowledgeItems[idx] = saved
                } else {
                    store.settings.knowledgeItems.insert(saved, at: 0)
                }
                store.persistLocalSettings()
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.plainText, .sourceCode, .json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                do {
                    let text = try String(contentsOf: url, encoding: .utf8)
                    let clipped = String(text.prefix(6000))
                    let name = url.deletingPathExtension().lastPathComponent
                    let doc = KnowledgeItem(
                        title: name,
                        content: clipped,
                        kind: .document,
                        isEnabled: true,
                        tags: [url.pathExtension.lowercased()]
                    )
                    store.settings.knowledgeItems.insert(doc, at: 0)
                    store.persistLocalSettings()
                    notice = "已导入「\(name)」到本地知识库"
                } catch {
                    notice = "导入失败：\(error.localizedDescription)"
                }
            case .failure(let err):
                notice = "导入失败：\(err.localizedDescription)"
            }
        }
        .alert("提示", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(notice ?? "")
        }
    }

    private func filterChip(_ title: String, kind: KnowledgeKind?) -> some View {
        let active = filterKind == kind
        return Button {
            ScritaHaptics.selection(enabled: store.settings.enableHaptics)
            filterKind = kind
        } label: {
            Text(title)
                .scritaChipSurface(active: active, height: 30)
        }
        .buttonStyle(.scritaPressable(scale: 0.95))
    }

    private func binding(for id: UUID) -> Binding<Bool> {
        Binding(
            get: { store.settings.knowledgeItems.first(where: { $0.id == id })?.isEnabled ?? false },
            set: { newVal in
                if let idx = store.settings.knowledgeItems.firstIndex(where: { $0.id == id }) {
                    store.settings.knowledgeItems[idx].isEnabled = newVal
                    store.persistLocalSettings()
                }
            }
        )
    }
}

private struct KnowledgeItemEditorSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var draft: KnowledgeItem
    @State private var tagsText: String
    let onSave: (KnowledgeItem) -> Void

    init(item: KnowledgeItem, onSave: @escaping (KnowledgeItem) -> Void) {
        _draft = State(initialValue: item)
        _tagsText = State(initialValue: item.tags.joined(separator: ", "))
        self.onSave = onSave
    }

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("标题（如：我的 API 规范）", text: $draft.title)
                    Picker("类型", selection: $draft.kind) {
                        ForEach(KnowledgeKind.allCases) { k in
                            Text(k.label).tag(k)
                        }
                    }
                    .pickerStyle(.segmented)
                    TextField("标签（逗号分隔，用于 RAG 匹配）", text: $tagsText)
                        .font(.caption)
                    Toggle("启用", isOn: $draft.isEnabled)
                }

                Section("内容") {
                    TextEditor(text: $draft.content)
                        .frame(minHeight: 160)
                        .font(.subheadline)
                }
            }
            .scrollContentBackground(.hidden)
            .background(ScritaTheme.canvasBackground(isDark: isDark))
            .navigationTitle(draft.title.isEmpty ? "新建条目" : "编辑条目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        var copy = draft
                        copy.title = copy.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        copy.content = copy.content.trimmingCharacters(in: .whitespacesAndNewlines)
                        copy.tags = tagsText
                            .split(whereSeparator: { $0 == "," || $0 == "，" })
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        copy.updatedAt = Date()
                        onSave(copy)
                        dismiss()
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
