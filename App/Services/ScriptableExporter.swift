import Foundation
import UIKit
import ScritaCore

@MainActor
final class ScriptableExporter {
    static let shared = ScriptableExporter()

    var isScriptableInstalled: Bool {
        guard let url = URL(string: "scriptable://") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    @discardableResult
    func copyAndOpenNew(code: String, projectName: String) -> URL? {
        UIPasteboard.general.string = code
        let url = ScriptableURLBuilder.buildURL(mode: .add, scriptName: projectName)
        if let url {
            UIApplication.shared.open(url)
            AppLogger.shared.record(
                category: .export,
                level: .info,
                title: "已复制代码并跳转新建 Scriptable",
                detail: "\(projectName) → \(url.absoluteString) (\(code.count) chars)"
            )
        }
        return url
    }

    @discardableResult
    func openExistingInScriptable(projectName: String, mode: ScriptableJumpMode, filenameMode: ExportFilenameMode) -> URL? {
        let effectiveMode: ScriptableJumpMode = (mode == .add) ? .run : mode
        let filename = ScriptableURLBuilder.sanitizedFilename(from: projectName, mode: filenameMode)
        let scriptName = ScriptableURLBuilder.scriptName(fromFilename: filename)
        let url = ScriptableURLBuilder.buildURL(mode: effectiveMode, scriptName: scriptName, openEditor: true)
        if let url {
            UIApplication.shared.open(url)
            AppLogger.shared.record(
                category: .export,
                level: .info,
                title: "跳转 Scriptable (\(effectiveMode.label))",
                detail: url.absoluteString
            )
        }
        return url
    }

    func makeTemporaryJSFile(code: String, projectName: String, filenameMode: ExportFilenameMode) throws -> URL {
        let filename = ScriptableURLBuilder.sanitizedFilename(from: projectName, mode: filenameMode)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        try code.write(to: url, atomically: true, encoding: .utf8)
        AppLogger.shared.record(
            category: .export,
            level: .info,
            title: "已生成临时 .js 导出文件",
            detail: url.lastPathComponent
        )
        return url
    }

    func copyToClipboard(_ code: String) {
        UIPasteboard.general.string = code
        AppLogger.shared.record(
            category: .export,
            level: .info,
            title: "已复制脚本代码到剪贴板",
            detail: "\(code.count) chars"
        )
    }
}
