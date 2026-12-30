import Foundation
import Observation
import SwiftUI
import ScritaCore

@MainActor
@Observable
final class ScritaStore {
    var projects: [WidgetProject]
    var providers: [AIProvider]
    var settings: AppSettings
    var activeSelection: AIModelSelection?
    let chatGPT = ChatGPTAccounts()
    var selectedTab: Int = 0
    var activeProjectId: UUID?
    var pendingInitialPromptProjectId: UUID?
    var pendingInitialPromptText: String?
    var pendingDeepLinkProjectId: UUID?
    var cacheSizeLabel: String = "0 KB"

    private let repository = WorkspaceRepository.shared

    init() {
        let loaded = repository.load()
        var savedSettings = loaded.settings
        var savedProviders = loaded.providers
        var savedProjects = loaded.projects

        var didMutate = false

        // Migration 1: Remove legacy hardcoded placeholder models for unconfigured providers
        for idx in savedProviders.indices {
            if !KeychainStore.hasKey(for: savedProviders[idx].id) && savedProviders[idx].hasOnlyLegacyPlaceholders {
                savedProviders[idx].models = []
                didMutate = true
            }
        }

        // Migration 2 & 3: Upgrade untouched legacy starter templates (v1 non-interactive or v2 gradient) to flat Nothing × Paper templates
        for idx in savedProjects.indices {
            let p = savedProjects[idx]
            let isLikelyUntouched = p.versions.count <= 2 &&
                p.versions.first?.code == p.code && p.versions.allSatisfy({ $0.source == .template }) &&
                (!p.code.contains("config.runsInWidget") || p.code.contains("LinearGradient"))
            if isLikelyUntouched, let upgraded = WidgetTemplates.upgradedCode(forLegacyProjectNamed: p.name) {
                savedProjects[idx].code = upgraded
                savedProjects[idx].supportedFamilies = WidgetFamily.allCases
                if p.name == "服务器监控环" { savedProjects[idx].name = "服务器监控" }
                if p.name == "考研倒数日" || p.name == "流光倒数日" { savedProjects[idx].name = "倒数日" }
                if p.name == "专注进度环" { savedProjects[idx].name = "专注计数" }
                if p.name == "汇率与天气" { savedProjects[idx].name = "汇率" }
                let nextV = savedProjects[idx].currentVersion + 1
                savedProjects[idx].versions.insert(
                    WidgetSnapshot(version: nextV, source: .template, note: "升级为纯色点阵模板", code: upgraded),
                    at: 0
                )
                didMutate = true
            }
        }

        // Normalize legacy default prompt if empty or unchanged v2 gradient prompt
        let trimmedPrompt = savedSettings.systemPromptExtra.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedPrompt.isEmpty || trimmedPrompt.hasPrefix("偏好多色对角渐变背景") {
            savedSettings.systemPromptExtra = AppSettings().systemPromptExtra
            didMutate = true
        }

        self.settings = savedSettings
        self.providers = savedProviders
        self.projects = savedProjects

        if let sel = loaded.activeSelection,
           savedProviders.contains(where: { $0.id == sel.providerId && $0.visibleModels.contains(where: { $0.id == sel.modelId }) }) {
            self.activeSelection = sel
        } else if let firstP = savedProviders.first(where: { !$0.visibleModels.isEmpty }),
                  let firstM = firstP.visibleModels.first {
            self.activeSelection = AIModelSelection(providerId: firstP.id, modelId: firstM.id)
        } else {
            self.activeSelection = nil
        }

        if loaded.migratedFromLegacyDefaults {
            AppLogger.log(category: .system, level: .info, title: "工作区已迁移至独立文件存储", detail: "Application Support/ScritaWorkspace")
        }
        if didMutate {
            persist()
        }

        refreshCacheSize()
        WidgetBridgeService.shared.syncCatalog(projects: projects, allowLiveNetwork: settings.allowLiveNetwork)
    }

    func accentColor(isDark: Bool) -> Color {
        Color(hex: settings.resolvedAccentHex(isDark: isDark))
    }

    var preferredColorScheme: ColorScheme? {
        switch settings.appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// Returns only explicitly visible models; never falls back to hidden or placeholder models.
    var activeProviderAndModel: (provider: AIProvider, model: AIModelItem)? {
        // Never silently charge a different provider if a connection lacks a plan or model.
        if chatGPT.active != nil { return chatGPT.selection }
        if let sel = activeSelection,
           let provider = providers.first(where: { $0.id == sel.providerId }),
           let model = provider.models.first(where: { $0.id == sel.modelId && $0.isVisible }) {
            return (provider, model)
        }
        for provider in providers {
            if let model = provider.visibleModels.first {
                return (provider, model)
            }
        }
        return nil
    }

    func selectModel(providerId: UUID, modelId: String) {
        if chatGPT.active != nil { chatGPT.useAPIKey() }
        activeSelection = AIModelSelection(providerId: providerId, modelId: modelId)
        persist()
    }

    func addProvider(_ provider: AIProvider, apiKey: String) {
        var sanitized = provider
        sanitized.baseURL = OpenAICompatibleClient.normalizeBaseURL(provider.baseURL)
        providers.append(sanitized)
        let cleanKey = AIKeySanitizer.cleanKey(apiKey)
        if !cleanKey.isEmpty {
            KeychainStore.save(apiKey: cleanKey, for: sanitized.id)
        }
        if activeSelection == nil, let firstVis = sanitized.visibleModels.first {
            activeSelection = AIModelSelection(providerId: sanitized.id, modelId: firstVis.id)
        }
        AppLogger.shared.record(category: .system, level: .info, title: "已添加服务商：\(sanitized.name)", detail: "\(sanitized.baseURL) · models=\(sanitized.models.count)")
        persist()
    }

    func updateProvider(_ updated: AIProvider, apiKey: String? = nil) {
        guard let idx = providers.firstIndex(where: { $0.id == updated.id }) else { return }
        var sanitized = updated
        sanitized.baseURL = OpenAICompatibleClient.normalizeBaseURL(updated.baseURL)
        providers[idx] = sanitized
        if let apiKey {
            let cleanKey = AIKeySanitizer.cleanKey(apiKey)
            KeychainStore.save(apiKey: cleanKey, for: sanitized.id)
        }
        if let sel = activeSelection, sel.providerId == sanitized.id {
            if !sanitized.visibleModels.contains(where: { $0.id == sel.modelId }) {
                if let fallback = sanitized.visibleModels.first {
                    activeSelection = AIModelSelection(providerId: sanitized.id, modelId: fallback.id)
                } else if let otherP = providers.first(where: { !$0.visibleModels.isEmpty }),
                          let otherM = otherP.visibleModels.first {
                    activeSelection = AIModelSelection(providerId: otherP.id, modelId: otherM.id)
                } else {
                    activeSelection = nil
                }
            }
        } else if activeSelection == nil, let firstVis = sanitized.visibleModels.first {
            activeSelection = AIModelSelection(providerId: sanitized.id, modelId: firstVis.id)
        }
        persist()
    }

    func deleteProvider(id: UUID) {
        providers.removeAll { $0.id == id }
        KeychainStore.delete(for: id)
        if activeSelection?.providerId == id {
            if let nextP = providers.first(where: { !$0.visibleModels.isEmpty }),
               let nextM = nextP.visibleModels.first {
                activeSelection = AIModelSelection(providerId: nextP.id, modelId: nextM.id)
            } else {
                activeSelection = nil
            }
        }
        persist()
    }

    @discardableResult
    func createProject(
        name: String,
        code: String,
        category: String = "桌面",
        parameter: String = "",
        family: WidgetFamily? = nil,
        initialPrompt: String? = nil
    ) -> WidgetProject {
        let project = WidgetProject(
            name: name,
            category: category,
            code: code,
            widgetParameter: parameter,
            preferredFamily: family ?? settings.defaultPreviewFamily,
            supportedFamilies: code.contains("function lockSummary(") ? WidgetFamily.allCases : [.small, .medium, .large]
        )
        projects.insert(project, at: 0)
        if let prompt = initialPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !prompt.isEmpty {
            pendingInitialPromptProjectId = project.id
            pendingInitialPromptText = prompt
        }
        persist()
        return project
    }

    func consumePendingPrompt(for projectId: UUID) -> String? {
        guard pendingInitialPromptProjectId == projectId else { return nil }
        let text = pendingInitialPromptText
        pendingInitialPromptProjectId = nil
        pendingInitialPromptText = nil
        return text
    }

    func cloneTemplate(_ template: WidgetProject) -> WidgetProject {
        let copy = WidgetProject(
            name: template.name,
            category: template.category,
            code: template.code,
            widgetParameter: template.widgetParameter,
            preferredFamily: template.preferredFamily,
            supportedFamilies: template.supportedFamilies
        )
        projects.insert(copy, at: 0)
        persist()
        return copy
    }

    @discardableResult
    func duplicateProject(_ project: WidgetProject) -> WidgetProject {
        let copy = WidgetProject(
            name: "\(project.name) 副本",
            category: project.category,
            code: project.code,
            widgetParameter: project.widgetParameter,
            preferredFamily: project.preferredFamily,
            supportedFamilies: project.supportedFamilies,
            versions: [WidgetSnapshot(version: 1, source: .manualEdit, note: "从「\(project.name)」复制", code: project.code)]
        )
        projects.insert(copy, at: 0)
        persist()
        return copy
    }

    func togglePin(projectId: UUID) {
        guard let idx = projects.firstIndex(where: { $0.id == projectId }) else { return }
        projects[idx].isPinned.toggle()
        persist()
    }

    func renameProject(id: UUID, newName: String, category: String? = nil) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = projects.firstIndex(where: { $0.id == id }) else { return }
        projects[idx].name = trimmed
        if let category { projects[idx].category = category }
        projects[idx].updatedAt = Date()
        persist()
    }

    func updateProject(_ project: WidgetProject) {
        guard let idx = projects.firstIndex(where: { $0.id == project.id }) else { return }
        var updated = project
        updated.updatedAt = Date()
        projects[idx] = updated
        persist()
    }

    func deleteProject(id: UUID) {
        projects.removeAll { $0.id == id }
        persist()
    }

    func deleteProjects(at offsets: IndexSet) {
        projects.remove(atOffsets: offsets)
        persist()
    }

    func restoreStarterTemplates() -> Int {
        let existingNames = Set(projects.map(\.name))
        var added = 0
        for tpl in WidgetTemplates.starterProjects where !existingNames.contains(tpl.name) {
            projects.append(tpl)
            added += 1
        }
        if added > 0 { persist() }
        return added
    }

    func exportAllBackupJSON() -> URL? {
        repository.exportArchive(projects: projects, settings: settings, providers: providers)
    }

    func importBackupJSON(from url: URL) throws -> Int {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let incoming = try repository.decodeBackupProjects(from: data)
        var existingIds = Set(projects.map(\.id))
        var imported = 0
        for var p in incoming {
            if existingIds.contains(p.id) {
                p.id = UUID()
                p.name += " (导入)"
            }
            existingIds.insert(p.id)
            projects.insert(p, at: 0)
            imported += 1
        }
        if imported > 0 {
            persist()
            AppLogger.shared.record(category: .system, level: .info, title: "已导入备份组件：\(imported) 个", detail: url.lastPathComponent)
        }
        return imported
    }

    func clearCache() {
        URLCache.shared.removeAllCachedResponses()
        WidgetThumbnailCache.shared.clear()
        let tmp = FileManager.default.temporaryDirectory
        if let items = try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil) {
            for item in items { try? FileManager.default.removeItem(at: item) }
        }
        refreshCacheSize()
        AppLogger.shared.record(category: .system, level: .info, title: "已清理应用与预览缓存")
    }

    func refreshCacheSize() {
        let bytes = Int64(URLCache.shared.currentDiskUsage + URLCache.shared.currentMemoryUsage)
        if bytes < 1024 {
            cacheSizeLabel = "0 KB"
        } else {
            let formatter = ByteCountFormatter()
            formatter.allowedUnits = [.useKB, .useMB]
            formatter.countStyle = .file
            cacheSizeLabel = formatter.string(fromByteCount: bytes)
        }
    }

    func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "scrita",
              url.host?.lowercased() == "widget" else { return }
        let rawId = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .removingPercentEncoding ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !rawId.isEmpty else { return }

        if let uuid = UUID(uuidString: rawId), projects.contains(where: { $0.id == uuid }) {
            selectedTab = 0
            pendingDeepLinkProjectId = uuid
            return
        }
        if rawId.hasPrefix("template:") {
            let tplName = String(rawId.dropFirst("template:".count))
            if let match = projects.first(where: { $0.name == tplName }) {
                selectedTab = 0
                pendingDeepLinkProjectId = match.id
            }
        }
    }

    /// Persist the same app preference from search, the switchboard, a page
    /// or a contextual control. Only the network policy is shared with widgets.
    func setPreference(_ option: SettingsSwitch, to value: Bool) {
        guard let path = option.keyPath, settings[keyPath: path] != value else { return }
        settings[keyPath: path] = value
        persistLocalSettings()
        if option == .network {
            WidgetBridgeService.shared.syncCatalog(projects: projects, allowLiveNetwork: value)
        }
    }

    /// Local display and conversation preferences don't change the catalog.
    func persistLocalSettings() {
        repository.saveSettings(settings)
    }

    func persist() {
        repository.save(projects: projects, providers: providers, settings: settings, selection: activeSelection)
        WidgetBridgeService.shared.syncCatalog(projects: projects, allowLiveNetwork: settings.allowLiveNetwork)
    }
}
