import Foundation
import UIKit
import UniformTypeIdentifiers
import ScritaCore

@MainActor
final class ScriptableExporter {
    static let shared = ScriptableExporter()
    private let bookmarkKey = "com.liueggy.scrita.scriptableFolderBookmark"

    var isFolderBound: Bool {
        UserDefaults.standard.data(forKey: bookmarkKey) != nil
    }

    var isScriptableInstalled: Bool {
        guard let url = URL(string: "scriptable://") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    func saveFolderBookmark(for url: URL) throws {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let data = try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(data, forKey: bookmarkKey)
    }

    func clearFolderBookmark() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
    }

    func writeAndOpen(code: String, projectName: String, mode: ScriptableJumpMode, filenameMode: ExportFilenameMode) throws -> URL? {
        let filename = ScriptableURLBuilder.sanitizedFilename(from: projectName, mode: filenameMode)
        let scriptName = ScriptableURLBuilder.scriptName(fromFilename: filename)

        if mode == .add {
            UIPasteboard.general.string = code
            let url = ScriptableURLBuilder.buildURL(mode: .add, scriptName: scriptName)
            if let url { UIApplication.shared.open(url) }
            return url
        }

        guard let bookmark = UserDefaults.standard.data(forKey: bookmarkKey) else {
            UIPasteboard.general.string = code
            let url = ScriptableURLBuilder.buildURL(mode: .add, scriptName: scriptName)
            if let url { UIApplication.shared.open(url) }
            return url
        }

        var isStale = false
        let folderURL = try URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale)
        let accessed = folderURL.startAccessingSecurityScopedResource()
        defer { if accessed { folderURL.stopAccessingSecurityScopedResource() } }

        let targetURL = folderURL.appendingPathComponent(filename)
        try code.write(to: targetURL, atomically: true, encoding: .utf8)

        let schemeURL = ScriptableURLBuilder.buildURL(mode: mode, scriptName: scriptName, openEditor: true)
        if let schemeURL {
            UIApplication.shared.open(schemeURL)
        }
        return schemeURL
    }

    func makeTemporaryJSFile(code: String, projectName: String, filenameMode: ExportFilenameMode) throws -> URL {
        let filename = ScriptableURLBuilder.sanitizedFilename(from: projectName, mode: filenameMode)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        try code.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func copyToClipboard(_ code: String) {
        UIPasteboard.general.string = code
    }
}
