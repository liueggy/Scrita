import Foundation
import Observation
import UIKit
import ScritaCore

@MainActor
@Observable
final class AppLogger {
    static let shared = AppLogger()

    private(set) var entries: [AppLogEntry] = []
    private let maxEntries = 500
    private let fileURL: URL

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
        self.fileURL = appSupport.appendingPathComponent("scrita-logs.json")
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([AppLogEntry].self, from: data) {
            self.entries = Array(decoded.prefix(maxEntries))
        }
    }

    var errorCount: Int {
        entries.filter { $0.level == .error }.count
    }

    func record(category: AppLogCategory, level: AppLogLevel, title: String, detail: String? = nil) {
        let entry = AppLogEntry(category: category, level: level, title: title, detail: detail)
        entries.insert(entry, at: 0)
        if entries.count > maxEntries {
            entries.removeLast(entries.count - maxEntries)
        }
        persist()
    }

    nonisolated static func log(category: AppLogCategory, level: AppLogLevel, title: String, detail: String? = nil) {
        Task { @MainActor in
            AppLogger.shared.record(category: category, level: level, title: title, detail: detail)
        }
    }

    func clear() {
        entries.removeAll()
        persist()
    }

    func formatReport(store: ScritaStore) -> String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "2"
        let device = UIDevice.current
        let systemInfo = "\(device.systemName) \(device.systemVersion) (\(device.model))"
        let modelInfo: String
        if let sel = store.activeProviderAndModel {
            modelInfo = "\(sel.provider.name) (\(sel.provider.hostLabel)) · \(sel.model.id)"
        } else {
            modelInfo = "未选择模型"
        }
        return AppLogFormatter.formatExportText(
            entries: entries,
            appVersion: "\(version) (\(build))",
            systemInfo: systemInfo,
            activeModelInfo: modelInfo
        )
    }

    func exportLogFile(store: ScritaStore) -> URL? {
        let text = formatReport(store: store)
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmmss"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("scrita-diagnostics-\(df.string(from: Date())).log")
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            record(category: .system, level: .info, title: "已导出诊断日志文件", detail: url.lastPathComponent)
            return url
        } catch {
            record(category: .system, level: .error, title: "导出日志失败", detail: error.localizedDescription)
            return nil
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
