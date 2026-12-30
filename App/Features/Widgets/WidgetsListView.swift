import SwiftUI
import UniformTypeIdentifiers
import ScritaCore

struct WidgetsListView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                ScritaSearchBar(text: $searchText, prompt: "搜索组件", id: "library.search")
                Menu {
                    Picker("排序", selection: $sortMode) {
                        ForEach(SortMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 14, weight: .semibold))
                        .scritaIconCircle(size: 40, active: sortMode != .pinnedFirst, accent: accent)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("排序")
                .accessibilityValue(sortMode.rawValue)

                Button {
                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.12)) {
                        store.setPreference(.compact, to: !store.settings.studio.compactLibrary)
                    }
                } label: {
                    Image(systemName: store.settings.studio.compactLibrary ? "rectangle.grid.1x2" : "list.bullet")
                        .font(.system(size: 14, weight: .semibold))
                        .scritaIconCircle(size: 40, active: false, accent: accent)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.scritaPressable)
                .accessibilityLabel(store.settings.studio.compactLibrary ? "切换到卡片" : "切换到紧凑列表")
                .accessibilityValue(store.settings.studio.compactLibrary ? "紧凑" : "卡片")
                .accessibilityIdentifier("library.density")
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(filters, id: \.self) { chip in
                        let active = selectedFilter == chip
                        Button {
                            ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                            withAnimation(.spring(duration: 0.24, bounce: 0.12)) {
                                selectedFilter = chip
                            }
                        } label: {
                            HStack(spacing: 4) {
                                if chip == "置顶" {
                                    Image(systemName: "pin.fill")
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                Text(chip)
                            }
                            .scritaChipSurface(active: active, height: 30)
                            .frame(minHeight: 38)
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .buttonStyle(.scritaPressable(scale: 0.95))
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func projectRow(_ project: WidgetProject) -> some View {
        let isCompact = store.settings.studio.compactLibrary
        return ZStack(alignment: isCompact ? .trailing : .bottomTrailing) {
            Button {
                navigationPath.append(project.id)
            } label: {
                WidgetRowCard(project: project, accent: accent, compact: isCompact)
            }
            .buttonStyle(.scritaPressable(scale: 0.986, opacity: 0.95))
            .accessibilityLabel(project.name)
            .contextMenu { projectActions(project) }

            Menu {
                projectActions(project)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                    .frame(width: 32, height: 32)
                    .background(ScritaTheme.subtleFill(isDark: isDark), in: Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.6)
                    )
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(project.name + "的操作")
            .accessibilityIdentifier("library.actions." + project.name)
            .confirmationDialog(
                "确认删除「\(project.name)」？",
                isPresented: Binding(
                    get: { deleteTarget?.id == project.id },
                    set: { if !$0 && deleteTarget?.id == project.id { deleteTarget = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("删除", role: .destructive) {
                    ScritaHaptics.warning(enabled: store.settings.enableHaptics)
                    withAnimation(.spring(duration: 0.28, bounce: 0.1)) {
                        store.deleteProject(id: project.id)
                    }
                    deleteTarget = nil
                }
                Button("取消", role: .cancel) { deleteTarget = nil }
            }
            .padding(.trailing, 8)
            .padding(.bottom, isCompact ? 0 : 8)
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
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    ScritaHaptics.warning(enabled: store.settings.enableHaptics)
                                    withAnimation(.spring(duration: 0.28, bounce: 0.1)) {
                                        store.deleteProject(id: project.id)
                                    }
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

    private var isDark: Bool { colorScheme == .dark }

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "zh_Hans_CN")
        f.unitsStyle = .short
        return f
    }()

    private var thumbnail: some View {
        ZStack {
            WidgetLiveThumbnailView(
                project: project,
                family: project.preferredFamily,
                wallpaper: isDark ? .obsidian : .minimal
            )
            .clipShape(RoundedRectangle(cornerRadius: compact ? 11 : 15, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: compact ? 11 : 15, style: .continuous)
                    .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.6)
            )

            if !compact {
                VStack {
                    HStack {
                        if project.isPinned {
                            HStack(spacing: 3) {
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text("置顶")
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .foregroundStyle(accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(ScritaTheme.cardBackground(isDark: isDark).opacity(0.92), in: Capsule())
                            .overlay(Capsule().strokeBorder(accent.opacity(0.28), lineWidth: 0.6))
                        }
                        Spacer()
                        Text(project.preferredFamily.shortLabel)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(ScritaTheme.cardBackground(isDark: isDark).opacity(0.90), in: Capsule())
                            .overlay(Capsule().strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.6))
                    }
                    Spacer()
                }
                .padding(8)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if compact && project.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accent)
                }
                Text(project.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                    .lineLimit(1)
                Text("v\(project.currentVersion)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(accent.opacity(0.11), in: Capsule())
            }
            HStack(spacing: 5) {
                Text(project.category)
                    .font(.caption)
                    .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                Text("·")
                    .font(.caption)
                    .foregroundStyle(ScritaTheme.inkTertiary(isDark: isDark))
                Text(Self.relativeFormatter.localizedString(for: project.updatedAt, relativeTo: Date()))
                    .font(.caption)
                    .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                if compact {
                    Text("· \(project.preferredFamily.shortLabel)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(ScritaTheme.inkTertiary(isDark: isDark))
                }
            }
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 42)
    }

    var body: some View {
        Group {
            if compact {
                HStack(spacing: 12) {
                    thumbnail.frame(width: 104, height: 62)
                    caption
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    thumbnail.frame(height: project.preferredFamily == .large ? 186 : 140)
                    caption.padding(.horizontal, 4).padding(.bottom, 3)
                }
            }
        }
        .padding(10)
        .scritaCardSurface(cornerRadius: 20)
        .contentShape(Rectangle())
    }
}
