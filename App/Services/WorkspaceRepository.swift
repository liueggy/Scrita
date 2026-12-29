import Foundation
import ScritaCore

struct ScritaBackupArchive: Codable, Sendable {
    var version: String
    var exportedAt: Date
    var projects: [WidgetProject]
    var settings: AppSettings?
    var providersMetadata: [AIProvider]?

    init(
        version: String = "2.0",
        exportedAt: Date = Date(),
        projects: [WidgetProject],
        settings: AppSettings? = nil,
        providersMetadata: [AIProvider]? = nil
    ) {
        self.version = version
        self.exportedAt = exportedAt
        self.projects = projects
        self.settings = settings
        self.providersMetadata = providersMetadata
    }
}

struct WorkspaceSnapshot: Sendable {
    var projects: [WidgetProject]
    var providers: [AIProvider]
    var settings: AppSettings
    var activeSelection: AIModelSelection?
    var migratedFromLegacyDefaults: Bool
}

/// Atomic file-system persistence under `Application Support/ScritaWorkspace/`.
/// Automatically migrates legacy v1.x `UserDefaults` data on first launch.
final class WorkspaceRepository: Sendable {
    static let shared = WorkspaceRepository()

    private let folderURL: URL
    private let projectsURL: URL
    private let providersURL: URL
    private let settingsURL: URL
    private let selectionURL: URL

    private let legacyProjectsKey = "com.liueggy.scrita.projects"
    private let legacyProvidersKey = "com.liueggy.scrita.providers"
    private let legacySettingsKey = "com.liueggy.scrita.settings"
    private let legacySelectionKey = "com.liueggy.scrita.selection"
    private let legacyBookmarkKey = "com.liueggy.scrita.scriptableFolderBookmark"

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("ScritaWorkspace", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.folderURL = dir
        self.projectsURL = dir.appendingPathComponent("projects.json")
        self.providersURL = dir.appendingPathComponent("providers.json")
        self.settingsURL = dir.appendingPathComponent("settings.json")
        self.selectionURL = dir.appendingPathComponent("selection.json")
    }

    func load() -> WorkspaceSnapshot {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: legacyBookmarkKey)

        let hasWorkspaceFiles = FileManager.default.fileExists(atPath: projectsURL.path)
        var migrated = false

        let settings: AppSettings
        if let decoded = readJSON(AppSettings.self, from: settingsURL) {
            settings = decoded
        } else if let legacy = decodeDefaults(AppSettings.self, key: legacySettingsKey) {
            settings = legacy
            migrated = true
        } else {
            settings = AppSettings()
        }

        let providers: [AIProvider]
        if let decoded = readJSON([AIProvider].self, from: providersURL) {
            providers = decoded
        } else if let legacy = decodeDefaults([AIProvider].self, key: legacyProvidersKey) {
            providers = legacy
            migrated = true
        } else {
            providers = AIProvider.defaults
        }

        let projects: [WidgetProject]
        if let decoded = readJSON([WidgetProject].self, from: projectsURL) {
            projects = decoded
        } else if let legacy = decodeDefaults([WidgetProject].self, key: legacyProjectsKey) {
            projects = legacy
            migrated = true
        } else {
            projects = WidgetTemplates.starterProjects
        }

        let selection: AIModelSelection?
        if let decoded = readJSON(AIModelSelection.self, from: selectionURL) {
            selection = decoded
        } else if let legacy = decodeDefaults(AIModelSelection.self, key: legacySelectionKey) {
            selection = legacy
            migrated = true
        } else {
            selection = nil
        }

        if !hasWorkspaceFiles || migrated {
            save(projects: projects, providers: providers, settings: settings, selection: selection)
        }

        return WorkspaceSnapshot(
            projects: projects,
            providers: providers,
            settings: settings,
            activeSelection: selection,
            migratedFromLegacyDefaults: migrated
        )
    }

    func save(
        projects: [WidgetProject],
        providers: [AIProvider],
        settings: AppSettings,
        selection: AIModelSelection?
    ) {
        writeJSON(projects, to: projectsURL)
        writeJSON(providers, to: providersURL)
        saveSettings(settings)
        if let selection {
            writeJSON(selection, to: selectionURL)
        } else {
            try? FileManager.default.removeItem(at: selectionURL)
        }
    }

    func saveSettings(_ settings: AppSettings) {
        writeJSON(settings, to: settingsURL)
    }

    func exportArchive(projects: [WidgetProject], settings: AppSettings, providers: [AIProvider]) -> URL? {
        let archive = ScritaBackupArchive(
            version: "2.0",
            exportedAt: Date(),
            projects: projects,
            settings: settings,
            providersMetadata: providers
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(archive) else { return nil }
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmm"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("scrita-backup-\(df.string(from: Date())).json")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    func decodeBackupProjects(from data: Data) throws -> [WidgetProject] {
        let isoDecoder = JSONDecoder()
        isoDecoder.dateDecodingStrategy = .iso8601
        if let archive = try? isoDecoder.decode(ScritaBackupArchive.self, from: data) {
            return archive.projects
        }
        let defaultDecoder = JSONDecoder()
        if let archive = try? defaultDecoder.decode(ScritaBackupArchive.self, from: data) {
            return archive.projects
        }
        if let legacyProjects = try? isoDecoder.decode([WidgetProject].self, from: data) {
            return legacyProjects
        }
        return try defaultDecoder.decode([WidgetProject].self, from: data)
    }

    private func readJSON<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func writeJSON<T: Encodable>(_ value: T, to url: URL) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private func decodeDefaults<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
