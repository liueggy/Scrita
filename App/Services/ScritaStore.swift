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
    var selectedTab: Int = 0
    var activeProjectId: UUID?
    var cacheSizeLabel: String = "0 KB"

    private let defaults = UserDefaults.standard
    private let projectsKey = "com.liueggy.scrita.projects"
    private let providersKey = "com.liueggy.scrita.providers"
    private let settingsKey = "com.liueggy.scrita.settings"
    private let selectionKey = "com.liueggy.scrita.selection"
    private let legacyBookmarkKey = "com.liueggy.scrita.scriptableFolderBookmark"

    init() {
        // Remove legacy iCloud folder bookmark (not supported for self-signed builds)
        defaults.removeObject(forKey: legacyBookmarkKey)

        let savedSettings = Self.decode(AppSettings.self, key: settingsKey) ?? AppSettings()
        var savedProviders = Self.decode([AIProvider].self, key: providersKey) ?? AIProvider.defaults
        var savedProjects = Self.decode([WidgetProject].self, key: projectsKey) ?? WidgetTemplates.starterProjects

        var didMigrate = false

        // Migration 1: Clear legacy hardcoded placeholder models for unconfigured providers
        for idx in savedProviders.indices {
            if !KeychainStore.hasKey(for: savedProviders[idx].id) && savedProviders[idx].hasOnlyLegacyPlaceholders {
                savedProviders[idx].models = []
                didMigrate = true
            }
        }

        // Migration 2: Upgrade untouched v1 non-interactive starter templates to v1.1 interactive gradient templates
        for idx in savedProjects.indices {
            let p = savedProjects[idx]
            let isLikelyUntouched = p.versions.count <= 2 &&
                !p.versions.contains(where: { $0.source == .manualEdit || $0.source == .aiFix }) &&
                !p.code.contains("config.runsInWidget")
            if isLikelyUntouched, let upgraded = WidgetTemplates.upgradedCode(forLegacyProjectNamed: p.name) {
                savedProjects[idx].code = upgraded
                if p.name == "考研倒数日" {
                    savedProjects[idx].name = "流光倒数日"
                }
                let nextV = savedProjects[idx].currentVersion + 1
                savedProjects[idx].versions.insert(
                    WidgetSnapshot(version: nextV, source: .template, note: "升级为渐变交互模板", code: upgraded),
                    at: 0
                )
                didMigrate = true
            }
        }

        self.settings = savedSettings
        self.providers = savedProviders
        self.projects = savedProjects

        if let sel = Self.decode(AIModelSelection.self, key: selectionKey),
           savedProviders.contains(where: { $0.id == sel.providerId && $0.visibleModels.contains(where: { $0.id == sel.modelId }) }) {
            self.activeSelection = sel
        } else if let firstP = savedProviders.first(where: { !$0.visibleModels.isEmpty }),
                  let firstM = firstP.visibleModels.first {
            self.activeSelection = AIModelSelection(providerId: firstP.id, modelId: firstM.id)
        } else {
            self.activeSelection = nil
        }

        if didMigrate {
            persist()
            AppLogger.log(category: .system, level: .info, title: "已完成 v1.1 数据迁移", detail: "清理占位模型与升级默认渐变交互模板")
        }

        refreshCacheSize()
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

    func createProject(name: String, code: String, category: String = "桌面", parameter: String = "", family: WidgetFamily? = nil) -> WidgetProject {
        let project = WidgetProject(
            name: name,
            category: category,
            code: code,
            widgetParameter: parameter,
            preferredFamily: family ?? settings.defaultPreviewFamily
        )
        projects.insert(project, at: 0)
        persist()
        return project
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

    func updateProject(_ project: WidgetProject) {
        guard let idx = projects.firstIndex(where: { $0.id == project.id }) else { return }
        var updated = project
        updated.updatedAt = Date()
        projects[idx] = updated
        persist()
    }

    func deleteProjects(at offsets: IndexSet) {
        projects.remove(atOffsets: offsets)
        persist()
    }

    func exportAllBackupJSON() -> URL? {
        guard let data = try? JSONEncoder().encode(projects) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("scrita-backup.json")
        try? data.write(to: url)
        return url
    }

    func clearCache() {
        URLCache.shared.removeAllCachedResponses()
        let tmp = FileManager.default.temporaryDirectory
        if let items = try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil) {
            for item in items { try? FileManager.default.removeItem(at: item) }
        }
        refreshCacheSize()
        AppLogger.shared.record(category: .system, level: .info, title: "已清理应用缓存")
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

    func persist() {
        if let data = try? JSONEncoder().encode(settings) { defaults.set(data, forKey: settingsKey) }
        if let data = try? JSONEncoder().encode(providers) { defaults.set(data, forKey: providersKey) }
        if let data = try? JSONEncoder().encode(projects) { defaults.set(data, forKey: projectsKey) }
        if let sel = activeSelection, let data = try? JSONEncoder().encode(sel) {
            defaults.set(data, forKey: selectionKey)
        } else {
            defaults.removeObject(forKey: selectionKey)
        }
    }

    private static func decode<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
