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
    var isScriptableFolderBound: Bool
    var cacheSizeLabel: String = "0 KB"

    private let defaults = UserDefaults.standard
    private let projectsKey = "com.liueggy.scrita.projects"
    private let providersKey = "com.liueggy.scrita.providers"
    private let settingsKey = "com.liueggy.scrita.settings"
    private let selectionKey = "com.liueggy.scrita.selection"

    init() {
        let savedSettings = Self.decode(AppSettings.self, key: settingsKey) ?? AppSettings()
        let savedProviders = Self.decode([AIProvider].self, key: providersKey) ?? AIProvider.defaults
        let savedProjects = Self.decode([WidgetProject].self, key: projectsKey) ?? WidgetTemplates.starterProjects

        self.settings = savedSettings
        self.providers = savedProviders
        self.projects = savedProjects
        self.isScriptableFolderBound = ScriptableExporter.shared.isFolderBound

        if let sel = Self.decode(AIModelSelection.self, key: selectionKey) {
            self.activeSelection = sel
        } else if let firstP = savedProviders.first, let firstM = firstP.visibleModels.first ?? firstP.models.first {
            self.activeSelection = AIModelSelection(providerId: firstP.id, modelId: firstM.id)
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
        if let firstP = providers.first, let firstM = firstP.models.first {
            return (firstP, firstM)
        }
        return nil
    }

    func selectModel(providerId: UUID, modelId: String) {
        activeSelection = AIModelSelection(providerId: providerId, modelId: modelId)
        persist()
    }

    func addProvider(_ provider: AIProvider, apiKey: String) {
        providers.append(provider)
        if !apiKey.isEmpty {
            KeychainStore.save(apiKey: apiKey, for: provider.id)
        }
        if let firstVis = provider.visibleModels.first {
            activeSelection = AIModelSelection(providerId: provider.id, modelId: firstVis.id)
        }
        persist()
    }

    func updateProvider(_ updated: AIProvider, apiKey: String? = nil) {
        guard let idx = providers.firstIndex(where: { $0.id == updated.id }) else { return }
        providers[idx] = updated
        if let apiKey {
            KeychainStore.save(apiKey: apiKey, for: updated.id)
        }
        if let sel = activeSelection, sel.providerId == updated.id {
            if !updated.visibleModels.contains(where: { $0.id == sel.modelId }) {
                if let fallback = updated.visibleModels.first {
                    activeSelection = AIModelSelection(providerId: updated.id, modelId: fallback.id)
                } else {
                    activeSelection = nil
                }
            }
        }
        persist()
    }

    func deleteProvider(id: UUID) {
        providers.removeAll { $0.id == id }
        KeychainStore.delete(for: id)
        if activeSelection?.providerId == id {
            activeSelection = providers.first.flatMap { p in
                (p.visibleModels.first ?? p.models.first).map { AIModelSelection(providerId: p.id, modelId: $0.id) }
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

    func refreshFolderBindingState() {
        isScriptableFolderBound = ScriptableExporter.shared.isFolderBound
    }

    func persist() {
        if let data = try? JSONEncoder().encode(settings) { defaults.set(data, forKey: settingsKey) }
        if let data = try? JSONEncoder().encode(providers) { defaults.set(data, forKey: providersKey) }
        if let data = try? JSONEncoder().encode(projects) { defaults.set(data, forKey: projectsKey) }
        if let sel = activeSelection, let data = try? JSONEncoder().encode(sel) { defaults.set(data, forKey: selectionKey) }
    }

    private static func decode<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
