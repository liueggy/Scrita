import Foundation

/// Lightweight widget metadata and source code synchronized between the host app
/// and the WidgetKit extension via an App Group container (or local fallback).
public struct SharedWidgetDescriptor: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var category: String
    public var code: String
    public var widgetParameter: String
    public var preferredFamily: WidgetFamily
    public var allowLiveNetwork: Bool
    public var updatedAt: Date

    public init(
        id: String,
        name: String,
        category: String,
        code: String,
        widgetParameter: String = "",
        preferredFamily: WidgetFamily = .medium,
        allowLiveNetwork: Bool = true,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.code = code
        self.widgetParameter = widgetParameter
        self.preferredFamily = preferredFamily
        self.allowLiveNetwork = allowLiveNetwork
        self.updatedAt = updatedAt
    }

    public init(project: WidgetProject, allowLiveNetwork: Bool) {
        self.init(
            id: project.id.uuidString,
            name: project.name,
            category: project.category,
            code: project.code,
            widgetParameter: project.widgetParameter,
            preferredFamily: project.preferredFamily,
            allowLiveNetwork: allowLiveNetwork,
            updatedAt: project.updatedAt
        )
    }

    public static func builtInFallbackDescriptors() -> [SharedWidgetDescriptor] {
        WidgetTemplates.allTemplates.map { tpl in
            SharedWidgetDescriptor(
                id: "template:\(tpl.name)",
                name: tpl.name,
                category: tpl.category,
                code: tpl.code,
                widgetParameter: tpl.widgetParameter,
                preferredFamily: tpl.preferredFamily,
                allowLiveNetwork: true,
                updatedAt: tpl.updatedAt
            )
        }
    }
}

public struct SharedWidgetCatalog: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var updatedAt: Date
    public var widgets: [SharedWidgetDescriptor]

    public init(schemaVersion: Int = 1, updatedAt: Date = Date(), widgets: [SharedWidgetDescriptor]) {
        self.schemaVersion = schemaVersion
        self.updatedAt = updatedAt
        self.widgets = widgets
    }
}

public struct SharedWidgetState: Codable, Equatable, Sendable {
    public var files: [String: String]
    public var kv: [String: String]
    public var updatedAt: Date

    public init(files: [String: String] = [:], kv: [String: String] = [:], updatedAt: Date = Date()) {
        self.files = files
        self.kv = kv
        self.updatedAt = updatedAt
    }
}

public struct SharedWidgetSnapshot: Codable, Equatable, Sendable {
    public var widget: RenderedWidget
    public var canvases: [String: DrawCanvasPayload]
    public var family: WidgetFamily
    public var isDark: Bool
    public var renderedAt: Date

    public init(
        widget: RenderedWidget,
        canvases: [String: DrawCanvasPayload] = [:],
        family: WidgetFamily,
        isDark: Bool,
        renderedAt: Date = Date()
    ) {
        self.widget = widget
        self.canvases = canvases
        self.family = family
        self.isDark = isDark
        self.renderedAt = renderedAt
    }
}

/// Parses entitlements from CMS-signed `embedded.mobileprovision` files to dynamically
/// discover App Group IDs after third-party P12 resigning (ESign / Feather / etc.).
public enum ProvisioningProfileParser {
    private static func plistDictionary(from data: Data) -> [String: Any]? {
        let endMarker = Data("</plist>".utf8)
        let xmlStart = Data("<?xml".utf8)
        let plistStart = Data("<plist".utf8)

        guard let startRange = data.range(of: xmlStart) ?? data.range(of: plistStart),
              let endRange = data.range(of: endMarker, in: startRange.lowerBound..<data.endIndex) else {
            return nil
        }
        let slice = data.subdata(in: startRange.lowerBound..<endRange.upperBound)
        return (try? PropertyListSerialization.propertyList(from: slice, options: [], format: nil)) as? [String: Any]
    }

    public static func extractAppGroups(from data: Data) -> [String] {
        guard let root = plistDictionary(from: data),
              let entitlements = root["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else {
            return []
        }
        var seen = Set<String>()
        var result: [String] = []
        for raw in groups {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && seen.insert(trimmed).inserted {
                result.append(trimmed)
            }
        }
        return result
    }

    public static func extractApplicationIdentifier(from data: Data) -> String? {
        guard let root = plistDictionary(from: data),
              let entitlements = root["Entitlements"] as? [String: Any],
              let appID = entitlements["application-identifier"] as? String else {
            return nil
        }
        let trimmed = appID.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public static func deriveMainBundleID(from bundleID: String) -> String {
        let trimmed = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasSuffix(".widget") && trimmed.count > 7 {
            return String(trimmed.dropLast(7))
        }
        return trimmed
    }

    public static func candidateGroupIDs(
        mainBundleID: String,
        infoPlistGroupID: String?,
        profileGroups: [String],
        customGroupID: String?
    ) -> [String] {
        var seen = Set<String>()
        var candidates: [String] = []
        func add(_ value: String?) {
            guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !trimmed.isEmpty,
                  !trimmed.contains("*"),
                  seen.insert(trimmed).inserted else { return }
            candidates.append(trimmed)
        }

        add(customGroupID)
        add(infoPlistGroupID)

        let cleanBundleID = mainBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        for group in profileGroups {
            let trimmed = group.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if trimmed.hasSuffix("*") {
                let prefix = String(trimmed.dropLast())
                if !prefix.isEmpty {
                    if !cleanBundleID.isEmpty {
                        add(prefix + cleanBundleID)
                    }
                    if prefix == "group." {
                        add(prefix + "com.liueggy.scrita")
                    }
                }
            } else {
                add(trimmed)
            }
        }

        if !cleanBundleID.isEmpty {
            add("group.\(cleanBundleID)")
        }
        add("group.com.liueggy.scrita")
        return candidates
    }
}

public enum SharedWidgetContainer {
    public struct AppGroupStatus: Sendable, Equatable {
        public var activeGroupID: String?
        public var containerURL: URL?
        public var mainBundleID: String
        public var profileAppGroups: [String]
        public var profileAppIdentifier: String?
        public var syncedWidgetCount: Int
        public var lastSyncedAt: Date?

        public var isConnected: Bool {
            activeGroupID != nil && containerURL != nil
        }

        public init(
            activeGroupID: String? = nil,
            containerURL: URL? = nil,
            mainBundleID: String,
            profileAppGroups: [String] = [],
            profileAppIdentifier: String? = nil,
            syncedWidgetCount: Int = 0,
            lastSyncedAt: Date? = nil
        ) {
            self.activeGroupID = activeGroupID
            self.containerURL = containerURL
            self.mainBundleID = mainBundleID
            self.profileAppGroups = profileAppGroups
            self.profileAppIdentifier = profileAppIdentifier
            self.syncedWidgetCount = syncedWidgetCount
            self.lastSyncedAt = lastSyncedAt
        }
    }

    public static func readProvisioningProfileData(in bundle: Bundle = .main) -> Data? {
        let localURL = bundle.bundleURL.appendingPathComponent("embedded.mobileprovision")
        if let data = try? Data(contentsOf: localURL), !data.isEmpty {
            return data
        }
        if bundle.bundleURL.pathExtension.lowercased() == "appex" {
            let parentAppURL = bundle.bundleURL
                .deletingLastPathComponent() // PlugIns/
                .deletingLastPathComponent() // *.app/
                .appendingPathComponent("embedded.mobileprovision")
            if let data = try? Data(contentsOf: parentAppURL), !data.isEmpty {
                return data
            }
        }
        return nil
    }

    public static func resolveAppGroup(bundle: Bundle = .main, customGroupID: String? = nil) -> AppGroupStatus {
        let rawBundleID = bundle.bundleIdentifier ?? "com.liueggy.scrita"
        let mainBundleID = ProvisioningProfileParser.deriveMainBundleID(from: rawBundleID)
        let profileData = readProvisioningProfileData(in: bundle)
        let profileGroups = profileData.map { ProvisioningProfileParser.extractAppGroups(from: $0) } ?? []
        let profileAppID = profileData.flatMap { ProvisioningProfileParser.extractApplicationIdentifier(from: $0) }
        let infoPlistGroup = bundle.object(forInfoDictionaryKey: "ScritaAppGroupIdentifier") as? String

        let candidates = ProvisioningProfileParser.candidateGroupIDs(
            mainBundleID: mainBundleID,
            infoPlistGroupID: infoPlistGroup,
            profileGroups: profileGroups,
            customGroupID: customGroupID
        )

        #if canImport(Darwin)
        let fm = FileManager.default
        for candidate in candidates {
            guard let url = fm.containerURL(forSecurityApplicationGroupIdentifier: candidate) else {
                continue
            }
            let widgetsDir = url.appendingPathComponent("ScritaWidgets", isDirectory: true)
            do {
                try fm.createDirectory(at: widgetsDir, withIntermediateDirectories: true)
                let storage = SharedWidgetStorage(baseDirectory: widgetsDir)
                let catalog = storage.loadCatalog()
                return AppGroupStatus(
                    activeGroupID: candidate,
                    containerURL: widgetsDir,
                    mainBundleID: mainBundleID,
                    profileAppGroups: profileGroups,
                    profileAppIdentifier: profileAppID,
                    syncedWidgetCount: catalog?.widgets.count ?? 0,
                    lastSyncedAt: catalog?.updatedAt
                )
            } catch {
                continue
            }
        }
        #else
        _ = candidates
        #endif

        return AppGroupStatus(
            activeGroupID: nil,
            containerURL: nil,
            mainBundleID: mainBundleID,
            profileAppGroups: profileGroups,
            profileAppIdentifier: profileAppID,
            syncedWidgetCount: 0,
            lastSyncedAt: nil
        )
    }

    public static func localFallbackStorageDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("ScritaWidgets", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}

/// Atomic file-system storage for catalog, per-widget state, and cached render snapshots.
public final class SharedWidgetStorage: Sendable {
    public let baseDirectory: URL
    private let catalogURL: URL
    private let statesDirectory: URL
    private let snapshotsDirectory: URL

    public init(baseDirectory: URL) {
        self.baseDirectory = baseDirectory
        self.catalogURL = baseDirectory.appendingPathComponent("catalog.json")
        self.statesDirectory = baseDirectory.appendingPathComponent("states", isDirectory: true)
        self.snapshotsDirectory = baseDirectory.appendingPathComponent("snapshots", isDirectory: true)
    }

    private func ensureDirectories() {
        let fm = FileManager.default
        try? fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: statesDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: snapshotsDirectory, withIntermediateDirectories: true)
    }

    public static func safeKey(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        var out = ""
        out.reserveCapacity(raw.count)
        for scalar in raw.unicodeScalars {
            if allowed.contains(scalar) {
                out.unicodeScalars.append(scalar)
            } else {
                out.append("_")
            }
        }
        return out.isEmpty ? "widget" : out
    }

    private func stateURL(for widgetId: String) -> URL {
        statesDirectory.appendingPathComponent("\(Self.safeKey(widgetId)).json")
    }

    private func snapshotURL(widgetId: String, family: WidgetFamily, isDark: Bool) -> URL {
        let mode = isDark ? "dark" : "light"
        return snapshotsDirectory.appendingPathComponent("\(Self.safeKey(widgetId))_\(family.rawValue)_\(mode).json")
    }

    private func writeJSON<T: Encodable>(_ value: T, to url: URL) throws {
        ensureDirectories()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(value)
        try data.write(to: url, options: .atomic)
    }

    private func readJSON<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    public func saveCatalog(_ catalog: SharedWidgetCatalog) throws {
        try writeJSON(catalog, to: catalogURL)
    }

    public func loadCatalog() -> SharedWidgetCatalog? {
        readJSON(SharedWidgetCatalog.self, from: catalogURL)
    }

    public func saveState(_ state: SharedWidgetState, for widgetId: String) throws {
        try writeJSON(state, to: stateURL(for: widgetId))
    }

    public func loadState(for widgetId: String) -> SharedWidgetState {
        readJSON(SharedWidgetState.self, from: stateURL(for: widgetId)) ?? SharedWidgetState()
    }

    public func saveSnapshot(_ snapshot: SharedWidgetSnapshot, widgetId: String, family: WidgetFamily, isDark: Bool) throws {
        try writeJSON(snapshot, to: snapshotURL(widgetId: widgetId, family: family, isDark: isDark))
    }

    public func loadSnapshot(widgetId: String, family: WidgetFamily, isDark: Bool) -> SharedWidgetSnapshot? {
        readJSON(SharedWidgetSnapshot.self, from: snapshotURL(widgetId: widgetId, family: family, isDark: isDark))
    }

    public func pruneDeletedWidgets(keeping ids: Set<String>) {
        let safeIDs = Set(ids.map { Self.safeKey($0) })
        let fm = FileManager.default

        if let stateFiles = try? fm.contentsOfDirectory(at: statesDirectory, includingPropertiesForKeys: nil) {
            for url in stateFiles where url.pathExtension == "json" {
                let stem = url.deletingPathExtension().lastPathComponent
                if !safeIDs.contains(stem) {
                    try? fm.removeItem(at: url)
                }
            }
        }

        if let snapFiles = try? fm.contentsOfDirectory(at: snapshotsDirectory, includingPropertiesForKeys: nil) {
            for url in snapFiles where url.pathExtension == "json" {
                let stem = url.deletingPathExtension().lastPathComponent
                let matchesKept = safeIDs.contains { stem.hasPrefix("\($0)_") }
                if !matchesKept {
                    try? fm.removeItem(at: url)
                }
            }
        }
    }
}
