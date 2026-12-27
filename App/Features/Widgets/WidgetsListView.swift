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
    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }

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

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                // Filter bar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(filters, id: \.self) { chip in
                            let active = selectedFilter == chip
                            Button {
                                ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                selectedFilter = chip
                            } label: {
                                HStack(spacing: 4) {
                                    if chip == "置顶" {
                                        Image(systemName: "pin.fill")
                                            .font(.system(size: 9))
                                    }
                                    Text(chip)
                                        .font(.caption.weight(.medium))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .foregroundStyle(active ? .white : .primary)
                                .background(
                                    active ? AnyShapeStyle(accent) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
                                    in: Capsule()
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }

                if filteredProjects.isEmpty {
                    ContentUnavailableView {
                        Label(searchText.isEmpty ? "暂无匹配组件" : "未找到组件", systemImage: "square.grid.2x2")
                    } description: {
                        Text(selectedFilter == "置顶" ? "长按或左滑组件即可置顶。" : "点击右上角 + 创建新组件或切换筛选。")
                    } actions: {
                        Button("新建组件") { showNewSheet = true }
                            .scritaPrimaryButton(tint: accent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(filteredProjects) { project in
                            Button {
                                navigationPath.append(project.id)
                            } label: {
                                WidgetRowCard(project: project, accent: accent)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(project.name)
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
                            .contextMenu {
                                Button {
                                    store.togglePin(projectId: project.id)
                                } label: {
                                    Label(project.isPinned ? "取消置顶" : "置顶", systemImage: project.isPinned ? "pin.slash" : "pin")
                                }
                                Button {
                                    renameTarget = project
                                    renameDraft = project.name
                                } label: {
                                    Label("重命名", systemImage: "pencil")
                                }
                                Button {
                                    store.duplicateProject(project)
                                } label: {
                                    Label("创建副本", systemImage: "doc.on.doc")
                                }
                                Button {
                                    exportProject = project
                                } label: {
                                    Label("导出至 Scriptable", systemImage: "arrow.up.right.square")
                                }
                                Divider()
                                Button(role: .destructive) {
                                    deleteTarget = project
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("组件")
            .searchable(text: $searchText, prompt: "搜索组件")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("排序", selection: $sortMode) {
                            ForEach(SortMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.subheadline.weight(.semibold))
                    }
                    .accessibilityLabel("排序")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showNewSheet = true
                        } label: {
                            Label("新建组件", systemImage: "sparkles")
                        }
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
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                    .accessibilityLabel("新建组件")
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
        }
    }
}

private struct WidgetRowCard: View {
    let project: WidgetProject
    let accent: Color

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            WidgetLiveThumbnailView(
                project: project,
                family: project.preferredFamily == .large ? .medium : project.preferredFamily,
                wallpaper: wallpaper(for: project.category)
            )
            .frame(height: 112)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 5) {
                    if project.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(5)
                            .background(.black.opacity(0.35), in: Circle())
                    }
                    if let ms = project.lastRenderMs {
                        Text("\(ms)ms")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.35), in: Capsule())
                    }
                }
                .padding(8)
            }

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(project.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text("v\(project.currentVersion)")
                            .font(.caption2.monospaced().weight(.semibold))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(accent.opacity(0.14), in: Capsule())
                    }
                    Text("\(project.category) · \(project.supportedFamilies.map(\.shortLabel).joined(separator: " ")) · \(Self.relativeFormatter.localizedString(for: project.updatedAt, relativeTo: Date()))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 4)
        }
        .padding(10)
        .scritaCardSurface(cornerRadius: 20)
    }

    private func wallpaper(for category: String) -> WidgetWallpaper {
        switch category {
        case "图表": return .indigo
        case "锁屏": return .aurora
        case "数据": return .ocean
        case "工具": return .obsidian
        default: return .sunset
        }
    }
}
