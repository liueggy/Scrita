import SwiftUI
import UniformTypeIdentifiers
import ScritaCore

struct WidgetsListView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var searchText = ""
    @State private var navigationPath: [UUID] = []
    @State private var showFileImporter = false
    @State private var importError: String?

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }

    private var filteredProjects: [WidgetProject] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.projects }
        return store.projects.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            List {
                ForEach(filteredProjects) { project in
                    Button {
                        navigationPath.append(project.id)
                    } label: {
                        WidgetRowCard(project: project, accent: accent)
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
                .onDelete { offsets in
                    store.deleteProjects(at: offsets)
                }
            }
            .listStyle(.plain)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("组件")
            .searchable(text: $searchText, prompt: "搜索")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            let p = store.createProject(name: "新组件", code: WidgetTemplates.serverMonitorCode)
                            navigationPath.append(p.id)
                        } label: {
                            Label("AI 创建", systemImage: "sparkles")
                        }
                        Button {
                            store.selectedTab = 1
                        } label: {
                            Label("从模板", systemImage: "square.stack.3d.up")
                        }
                        Button {
                            showFileImporter = true
                        } label: {
                            Label("导入 .js", systemImage: "doc")
                        }
                        Button {
                            if let text = UIPasteboard.general.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                let p = store.createProject(name: "剪贴板组件", code: text)
                                navigationPath.append(p.id)
                            }
                        } label: {
                            Label("剪贴板", systemImage: "doc.on.clipboard")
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
                        importError = error.localizedDescription
                    }
                case .failure(let error):
                    importError = error.localizedDescription
                }
            }
            .alert("导入失败", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
                Button("好", role: .cancel) {}
            } message: {
                Text(importError ?? "")
            }
        }
    }
}

private struct WidgetRowCard: View {
    let project: WidgetProject
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                LinearGradient(
                    colors: gradientColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                HStack(spacing: 12) {
                    Image(systemName: symbolName)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(project.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Text(project.supportedFamilies.map(\.shortLabel).joined(separator: " / "))
                            .font(.caption.monospaced())
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    Spacer()
                }
                .padding(14)
            }
            .frame(height: 88)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            HStack {
                Text(project.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("v\(project.currentVersion)")
                    .font(.caption.monospaced())
                    .foregroundStyle(accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(accent.opacity(0.14), in: Capsule())
                Spacer()
                Text(project.category)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 4)
        }
        .padding(10)
        .scritaCardSurface(cornerRadius: 20)
    }

    private var symbolName: String {
        switch project.category {
        case "图表": return "chart.xyaxis.line"
        case "锁屏": return "lock.circle"
        case "数据": return "globe"
        default: return "square.grid.2x2"
        }
    }

    private var gradientColors: [Color] {
        switch project.category {
        case "图表": return [Color(hex: "#4C1D95"), Color(hex: "#312E81"), Color(hex: "#0F172A")]
        case "锁屏": return [Color(hex: "#059669"), Color(hex: "#0D9488"), Color(hex: "#0F172A")]
        case "数据": return [Color(hex: "#0284C7"), Color(hex: "#4F46E5"), Color(hex: "#312E81")]
        default: return [Color(hex: "#F97316"), Color(hex: "#E11D48"), Color(hex: "#581C87")]
        }
    }
}
