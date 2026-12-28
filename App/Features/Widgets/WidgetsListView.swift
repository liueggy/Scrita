import SwiftUI
import UniformTypeIdentifiers
import ScritaCore

struct WidgetsListView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    enum SortMode: String, CaseIterable, Identifiable {
        case pinnedFirst = "置顶优先"
        case newest = "最近更新"
        case name = "名称 A-Z"
        var id: String { rawValue }
    }

    @State private var searchText = ""
    @State private var selectedFilter = "全部"
    @State private var sortMode: SortMode = .pinnedFirst
    @State private var navigationPath: [UUID] = []

    @State private var showNewSheet = false
    @State private var showFileImporter = false
    @State private var showBackupImporter = false
    @State private var importNotice: String?
    @State private var exportProject: WidgetProject?

    @State private var renameTarget: WidgetProject?
    @State private var renameDraft = ""
    @State private var deleteTarget: WidgetProject?

    private let filters = ["全部", "置顶", "桌面", "图表", "锁屏", "数据", "工具"]
    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    private var filteredProjects: [WidgetProject] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        var list = store.projects.filter { p in
            let matchSearch = q.isEmpty ||
                p.name.localizedCaseInsensitiveContains(q) ||
                p.category.localizedCaseInsensitiveContains(q)
            let matchFilter: Bool
            switch selectedFilter {
            case "全部": matchFilter = true
            case "置顶": matchFilter = p.isPinned
            default: matchFilter = p.category == selectedFilter
            }
            return matchSearch && matchFilter
        }
        switch sortMode {
        case .pinnedFirst:
            list.sort {
                if $0.isPinned != $1.isPinned { return $0.isPinned && !$1.isPinned }
                return $0.updatedAt > $1.updatedAt
            }
        case .newest:
            list.sort { $0.updatedAt > $1.updatedAt }
        case .name:
            list.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        return list
    }

    private var libraryControls: some View {
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                ScritaSearchBar(text: $searchText, prompt: "搜索组件", id: "library.search")
                Menu {
                    Picker("排序", selection: $sortMode) {
                        ForEach(SortMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .scritaIconCircle(size: 44, active: sortMode != .pinnedFirst, accent: accent)
                }
                .accessibilityLabel("排序")
                .accessibilityValue(sortMode.rawValue)

                Button {
                    store.settings.studio.compactLibrary.toggle()
                    store.persist()
                } label: {
                    Image(systemName: store.settings.studio.compactLibrary ? "rectangle.grid.1x2" : "list.bullet")
                        .scritaIconCircle(size: 44, active: false, accent: accent)
                }
                .accessibilityLabel(store.settings.studio.compactLibrary ? "切换到卡片" : "切换到紧凑列表")
                .accessibilityValue(store.settings.studio.compactLibrary ? "紧凑" : "卡片")
                .accessibilityIdentifier("library.density")
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(filters, id: \.self) { chip in
                        let active = selectedFilter == chip
                        Button {
                            ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                            selectedFilter = chip
                        } label: {
                            HStack(spacing: 4) {
                                if chip == "置顶" { Image(systemName: "pin.fill").font(.caption2) }
                                Text(chip)
                            }
                            .font(.subheadline.weight(active ? .semibold : .regular))
                            .foregroundStyle(active ? ScritaTheme.inkOnPrimary(isDark: isDark) : .secondary)
                            .padding(.horizontal, 11)
                            .frame(minHeight: 31)
                            .background(active ? ScritaTheme.inkPrimary(isDark: isDark) : Color.clear, in: Capsule())
                            .frame(minHeight: 42)
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func projectRow(_ project: WidgetProject) -> some View {
        ZStack(alignment: .bottomTrailing) {
            Button {
                navigationPath.append(project.id)
            } label: {
                WidgetRowCard(project: project, accent: accent, compact: store.settings.studio.compactLibrary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(project.name)
            .contextMenu { projectActions(project) }
            Menu {
                projectActions(project)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(project.name + "的操作")
            .accessibilityIdentifier("library.actions." + project.name)
            .padding(.bottom, store.settings.studio.compactLibrary ? 18 : 8)
            .padding(.trailing, 6)
        }
    }

    @ViewBuilder
    private func projectActions(_ project: WidgetProject) -> some View {
        Button(project.isPinned ? "取消置顶" : "置顶", systemImage: project.isPinned ? "pin.slash" : "pin") {
            store.togglePin(projectId: project.id)
        }
        Button("重命名", systemImage: "pencil") {
            renameTarget = project
            renameDraft = project.name
        }
        Button("创建副本", systemImage: "doc.on.doc") { store.duplicateProject(project) }
        Button("导出至 Scriptable", systemImage: "arrow.up.right.square") { exportProject = project }
        Divider()
        Button("删除", systemImage: "trash", role: .destructive) { deleteTarget = project }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                libraryControls.scritaEntrance()

                if filteredProjects.isEmpty {
                    ContentUnavailableView {
                        Label(searchText.isEmpty ? "暂无匹配组件" : "未找到组件", systemImage: "square.grid.2x2")
                    } description: {
                        Text(selectedFilter == "置顶" ? "长按或左滑组件即可置顶。" : "点击右上角 + 创建新组件或切换筛选。")
                    } actions: {
                        if !searchText.isEmpty || selectedFilter != "全部" {
                            Button("清空筛选") { searchText = ""; selectedFilter = "全部" }
                        } else {
                            Button("新建组件") { showNewSheet = true }
                                .scritaPrimaryButton(tint: accent)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(filteredProjects) { project in
                            projectRow(project)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    ScritaHaptics.light(enabled: store.settings.enableHaptics)
                                    store.togglePin(projectId: project.id)
                                } label: {
                                    Label(project.isPinned ? "取消置顶" : "置顶", systemImage: project.isPinned ? "pin.slash" : "pin")
                                }
                                .tint(.orange)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    deleteTarget = project
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                                Button {
                                    ScritaHaptics.light(enabled: store.settings.enableHaptics)
                                    store.duplicateProject(project)
                                } label: {
                                    Label("复制", systemImage: "doc.on.doc")
                                }
                                .tint(.indigo)
                            }

                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    .accessibilityIdentifier("library.projects")
                    .scritaEntrance(delay: 0.05)
                }
            }
            .background(ScritaTheme.canvasBackground(isDark: isDark))
            .navigationTitle("组件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button {
                            store.selectedTab = 1
                        } label: {
                            Label("从模板创建", systemImage: "square.stack.3d.up")
                        }
                        Divider()
                        Button {
                            showFileImporter = true
                        } label: {
                            Label("导入 .js 脚本", systemImage: "doc")
                        }
                        Button {
                            if let text = UIPasteboard.general.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                let p = store.createProject(name: "剪贴板组件", code: text)
                                navigationPath.append(p.id)
                            } else {
                                importNotice = "剪贴板为空"
                            }
                        } label: {
                            Label("从剪贴板创建", systemImage: "doc.on.clipboard")
                        }
                        Button {
                            showBackupImporter = true
                        } label: {
                            Label("导入备份 JSON", systemImage: "archivebox")
                        }
                    } label: {
                        Label("导入", systemImage: "square.and.arrow.down")
                            .labelStyle(.titleAndIcon)
                            .font(.subheadline.weight(.medium))
                    }
                    .accessibilityLabel("导入组件")
                    .accessibilityIdentifier("library.import")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showNewSheet = true } label: {
                        Label("新建", systemImage: "plus")
                            .labelStyle(.titleAndIcon)
                            .font(.subheadline.weight(.semibold))
                    }
                    .scritaPrimaryButton(tint: accent)
                    .accessibilityLabel("新建组件")
                    .accessibilityIdentifier("library.new")
                }
            }
            .navigationDestination(for: UUID.self) { id in
                StudioView(projectId: id)
            }
            .sheet(isPresented: $showNewSheet) {
                NewWidgetSheet { id in
                    navigationPath.append(id)
                }
            }
            .sheet(item: $exportProject) { proj in
                ExportSheet(project: proj)
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [UTType.javaScript, UTType.sourceCode, UTType.plainText],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let code = try String(contentsOf: url, encoding: .utf8)
                        let name = url.deletingPathExtension().lastPathComponent
                        let p = store.createProject(name: name, code: code)
                        navigationPath.append(p.id)
                    } catch {
                        importNotice = error.localizedDescription
                    }
                case .failure(let error):
                    importNotice = error.localizedDescription
                }
            }
            .fileImporter(
                isPresented: $showBackupImporter,
                allowedContentTypes: [UTType.json],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    do {
                        let count = try store.importBackupJSON(from: url)
                        importNotice = "已导入 \(count) 个组件"
                    } catch {
                        importNotice = "备份导入失败：\(error.localizedDescription)"
                    }
                case .failure(let error):
                    importNotice = error.localizedDescription
                }
            }
            .alert("重命名组件", isPresented: Binding(get: { renameTarget != nil }, set: { if !$0 { renameTarget = nil } })) {
                TextField("名称", text: $renameDraft)
                Button("取消", role: .cancel) { renameTarget = nil }
                Button("保存") {
                    if let target = renameTarget {
                        store.renameProject(id: target.id, newName: renameDraft)
                    }
                    renameTarget = nil
                }
            }
            .confirmationDialog(
                "确认删除「\(deleteTarget?.name ?? "")」？",
                isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }),
                titleVisibility: .visible
            ) {
                Button("删除", role: .destructive) {
                    if let target = deleteTarget {
                        store.deleteProject(id: target.id)
                        ScritaHaptics.warning(enabled: store.settings.enableHaptics)
                    }
                    deleteTarget = nil
                }
                Button("取消", role: .cancel) { deleteTarget = nil }
            }
            .alert("提示", isPresented: Binding(get: { importNotice != nil }, set: { if !$0 { importNotice = nil } })) {
                Button("好", role: .cancel) {}
            } message: {
                Text(importNotice ?? "")
            }
            .onAppear {
                if let targetId = store.pendingDeepLinkProjectId {
                    navigationPath = [targetId]
                    store.pendingDeepLinkProjectId = nil
                }
            }
            .onChange(of: store.pendingDeepLinkProjectId) { _, targetId in
                guard let targetId else { return }
                navigationPath = [targetId]
                store.pendingDeepLinkProjectId = nil
            }
        }
    }
}

private struct WidgetRowCard: View {
    let project: WidgetProject
    let accent: Color
    let compact: Bool
    @Environment(\.colorScheme) private var colorScheme

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "zh_Hans_CN")
        f.unitsStyle = .short
        return f
    }()

    private var thumbnail: some View {
        WidgetLiveThumbnailView(project: project, family: project.preferredFamily,
                                wallpaper: colorScheme == .dark ? .obsidian : .minimal)
            .clipShape(RoundedRectangle(cornerRadius: compact ? 11 : 15, style: .continuous))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                if project.isPinned {
                    Image(systemName: "pin.fill").font(.caption).foregroundStyle(accent)
                }
                Text(project.name).font(.headline).foregroundStyle(.primary).lineLimit(1)
                Text("v\(project.currentVersion)")
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(accent.opacity(0.10), in: Capsule())
            }
            Text("\(project.category) · \(Self.relativeFormatter.localizedString(for: project.updatedAt, relativeTo: Date()))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 40)
    }

    var body: some View {
        Group {
            if compact {
                HStack(spacing: 12) {
                    thumbnail.frame(width: 102, height: 60)
                    caption
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    thumbnail.frame(height: project.preferredFamily == .large ? 184 : 136)
                    caption.padding(.horizontal, 5).padding(.bottom, 3)
                }
            }
        }
        .padding(10)
        .scritaCardSurface(cornerRadius: 20)
        .contentShape(Rectangle())
    }
}
