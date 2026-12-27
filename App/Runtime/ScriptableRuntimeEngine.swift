import Foundation
import JavaScriptCore
import UIKit
import ScritaCore

struct ExecutedWidgetOutput {
    let result: RuntimeExecutionResult
    let canvasImages: [String: UIImage]
}

final class ScriptableRuntimeEngine: @unchecked Sendable {
    static let shared = ScriptableRuntimeEngine()
    private let queue = DispatchQueue(label: "com.liueggy.scrita.jsc", qos: .userInitiated)
    private let stateLock = NSLock()
    private var scriptFiles: [String: [String: String]] = [:]
    private var scriptKV: [String: [String: String]] = [:]

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df
    }()

    func resetState(for scriptName: String) {
        stateLock.lock()
        scriptFiles.removeValue(forKey: scriptName)
        scriptKV.removeValue(forKey: scriptName)
        stateLock.unlock()
    }

    func inspectSandboxState(for scriptName: String) -> (files: [String: String], kv: [String: String]) {
        stateLock.lock()
        let files = scriptFiles[scriptName] ?? [:]
        let kv = scriptKV[scriptName] ?? [:]
        stateLock.unlock()
        return (files, kv)
    }

    func execute(
        code: String,
        scriptName: String,
        family: WidgetFamily,
        parameter: String,
        queryParameters: [String: String] = [:],
        widgetAction: [String: Any]? = nil,
        isDark: Bool,
        allowLiveNetwork: Bool,
        timeoutSeconds: Int
    ) async -> ExecutedWidgetOutput {
        let actionCopy = widgetAction.map { dict -> [String: String] in
            var out: [String: String] = [:]
            for (k, v) in dict { out[k] = String(describing: v) }
            return out
        }
        let actionBool = widgetAction?["isOn"] as? Bool
        return await withCheckedContinuation { continuation in
            queue.async {
                var resolvedAction: [String: Any]?
                if let actionCopy {
                    var d: [String: Any] = actionCopy
                    if let actionBool { d["isOn"] = actionBool }
                    resolvedAction = d
                }
                let output = self.runSync(
                    code: code,
                    scriptName: scriptName,
                    family: family,
                    parameter: parameter,
                    queryParameters: queryParameters,
                    widgetAction: resolvedAction,
                    isDark: isDark,
                    allowLiveNetwork: allowLiveNetwork,
                    timeoutSeconds: timeoutSeconds
                )
                continuation.resume(returning: output)
            }
        }
    }

    private func runSync(
        code: String,
        scriptName: String,
        family: WidgetFamily,
        parameter: String,
        queryParameters: [String: String],
        widgetAction: [String: Any]?,
        isDark: Bool,
        allowLiveNetwork: Bool,
        timeoutSeconds: Int
    ) -> ExecutedWidgetOutput {
        let start = Date()
        var logs: [RuntimeLogEntry] = []
        let logLock = NSLock()
        func appendLog(_ level: RuntimeLogLevel, _ message: String) {
            logLock.lock()
            logs.append(RuntimeLogEntry(level: level, timestamp: Self.timeFormatter.string(from: Date()), message: message))
            logLock.unlock()
        }

        appendLog(.log, "JSC ready · \(family.scriptableName)")
        if !parameter.isEmpty {
            appendLog(.log, "args.widgetParameter = \"\(parameter)\"")
        }
        if !queryParameters.isEmpty {
            appendLog(.log, "args.queryParameters = \(queryParameters)")
        }
        if let widgetAction {
            appendLog(.log, "args.widgetAction = \(widgetAction)")
        }

        guard let context = JSContext() else {
            return ExecutedWidgetOutput(
                result: RuntimeExecutionResult(logs: logs, errorMessage: "无法初始化 JavaScriptCore", durationMs: 0),
                canvasImages: [:]
            )
        }

        var capturedError: String?
        var capturedLine: Int?
        context.exceptionHandler = { _, exception in
            guard let exception else { return }
            capturedError = exception.toString() ?? "Unknown JS Error"
            if let lineVal = exception.objectForKeyedSubscript("line"), lineVal.isNumber {
                capturedLine = Int(lineVal.toInt32())
            }
            appendLog(.error, capturedError ?? "JS Error")
        }

        // Inject native log bridge
        let logBlock: @convention(block) (String, String) -> Void = { level, message in
            let parsed = RuntimeLogLevel(rawValue: level) ?? .log
            appendLog(parsed, message)
        }
        context.setObject(logBlock, forKeyedSubscript: "__scritaLog" as NSString)
        context.setObject(isDark, forKeyedSubscript: "__scritaIsDark" as NSString)
        context.setObject(scriptName, forKeyedSubscript: "__scritaScriptName" as NSString)

        // Inject synchronous HTTP fetch bridge (running on worker queue)
        let fetchBlock: @convention(block) (String) -> String = { jsonReq in
            guard allowLiveNetwork else {
                appendLog(.warn, "已禁用实时网络请求")
                return #"{"statusCode":0,"error":"Live network disabled"}"#
            }
            guard let reqData = jsonReq.data(using: .utf8),
                  let reqObj = try? JSONSerialization.jsonObject(with: reqData) as? [String: Any],
                  let urlStr = reqObj["url"] as? String,
                  let url = URL(string: urlStr) else {
                return #"{"statusCode":0,"error":"Invalid URL"}"#
            }

            var req = URLRequest(url: url, timeoutInterval: TimeInterval(max(2, min(timeoutSeconds, 30))))
            let method = (reqObj["method"] as? String) ?? "GET"
            req.httpMethod = method
            if let headers = reqObj["headers"] as? [String: String] {
                for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
            }
            if let body = reqObj["body"] as? String {
                req.httpBody = body.data(using: .utf8)
            }

            let reqStart = Date()
            let sema = DispatchSemaphore(value: 0)
            var resultDict: [String: Any] = ["statusCode": 0, "body": ""]
            URLSession.shared.dataTask(with: req) { data, response, error in
                let ms = Int(Date().timeIntervalSince(reqStart) * 1000)
                if let error {
                    resultDict["error"] = error.localizedDescription
                    appendLog(.error, "\(method) \(url.host ?? urlStr) · \(error.localizedDescription)")
                } else {
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 200
                    let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                    resultDict["statusCode"] = status
                    resultDict["body"] = body
                    appendLog(.net, "\(method) \(url.host ?? urlStr) · \(status) (\(ms)ms)")
                }
                sema.signal()
            }.resume()
            _ = sema.wait(timeout: .now() + .seconds(max(2, min(timeoutSeconds, 30))))
            if let out = try? JSONSerialization.data(withJSONObject: resultDict),
               let str = String(data: out, encoding: .utf8) {
                return str
            }
            return #"{"statusCode":0,"error":"Encode failed"}"#
        }
        context.setObject(fetchBlock, forKeyedSubscript: "__scritaFetch" as NSString)

        let fetchImageBlock: @convention(block) (String) -> String? = { urlStr in
            guard allowLiveNetwork, let url = URL(string: urlStr) else { return nil }
            let sema = DispatchSemaphore(value: 0)
            var base64: String?
            URLSession.shared.dataTask(with: url) { data, _, _ in
                if let data { base64 = data.base64EncodedString() }
                sema.signal()
            }.resume()
            _ = sema.wait(timeout: .now() + .seconds(min(timeoutSeconds, 10)))
            return base64
        }
        context.setObject(fetchImageBlock, forKeyedSubscript: "__scritaFetchImage" as NSString)

        // Inject initial persistent state before bridge initialization
        stateLock.lock()
        let initialFiles = scriptFiles[scriptName] ?? [:]
        let initialKV = scriptKV[scriptName] ?? [:]
        stateLock.unlock()
        context.setObject(initialFiles, forKeyedSubscript: "__scritaInitialFiles" as NSString)
        context.setObject(initialKV, forKeyedSubscript: "__scritaInitialKV" as NSString)

        // Inject Scriptable bridge shim
        context.evaluateScript(ScriptableBridgeJS.source)

        // Inject config & args globals
        let configDict: [String: Any] = [
            "runsInApp": false,
            "runsInWidget": true,
            "runsInActionExtension": false,
            "runsWithSiri": false,
            "widgetFamily": family.scriptableName
        ]
        let argsDict: [String: Any] = [
            "widgetParameter": parameter,
            "plainTexts": [],
            "urls": [],
            "images": [],
            "fileURLs": [],
            "queryParameters": queryParameters,
            "widgetAction": widgetAction ?? NSNull()
        ]
        context.setObject(configDict, forKeyedSubscript: "config" as NSString)
        context.setObject(argsDict, forKeyedSubscript: "args" as NSString)

        // Async wrapper to support top-level await in Scriptable scripts
        let doneSema = DispatchSemaphore(value: 0)
        let onDone: @convention(block) (JSValue?) -> Void = { value in
            if let value, !value.isNull, !value.isUndefined {
                let errMsg = value.toString()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !errMsg.isEmpty && errMsg != "null" && errMsg != "undefined" {
                    capturedError = errMsg
                    appendLog(.error, errMsg)
                }
            }
            doneSema.signal()
        }
        context.setObject(onDone, forKeyedSubscript: "__scritaDone" as NSString)

        let wrappedScript = """
        (async () => {
        \(code)
        })().then(() => {
          __scritaDone("");
        }).catch((err) => {
          const lineInfo = (err && err.line) ? ` (Line ${err.line})` : "";
          __scritaDone(String(err) + lineInfo);
        });
        """

        context.evaluateScript(wrappedScript)
        if capturedError == nil {
            let waitResult = doneSema.wait(timeout: .now() + .seconds(max(2, min(timeoutSeconds, 30))))
            if waitResult == .timedOut {
                capturedError = "脚本执行超时（\(timeoutSeconds)s）"
                appendLog(.error, capturedError!)
            }
        }

        // Collect serialized widget tree, DrawContext canvases, and persisted state
        var renderedWidget: RenderedWidget?
        var canvases: [String: DrawCanvasPayload] = [:]
        var images: [String: UIImage] = [:]

        if let rawVal = context.evaluateScript("typeof __scritaCollectResult === 'function' ? __scritaCollectResult() : '{}'"),
           let rawStr = rawVal.toString(),
           let data = rawStr.data(using: .utf8) {
            struct Payload: Decodable {
                let widget: RenderedWidget?
                let canvases: [String: DrawCanvasPayload]?
                let files: [String: String]?
                let kv: [String: String]?
            }
            if let decoded = try? JSONDecoder().decode(Payload.self, from: data) {
                renderedWidget = decoded.widget
                canvases = decoded.canvases ?? [:]
                for (id, canvas) in canvases {
                    images[id] = DrawContextRenderer.render(canvas: canvas, isDark: isDark)
                }
                stateLock.lock()
                if let files = decoded.files { scriptFiles[scriptName] = files }
                if let kv = decoded.kv { scriptKV[scriptName] = kv }
                stateLock.unlock()
            }
        }

        let elapsedMs = max(1, Int(Date().timeIntervalSince(start) * 1000))
        if let err = capturedError {
            AppLogger.log(
                category: .runtime,
                level: .error,
                title: "脚本运行错误：\(scriptName)",
                detail: capturedLine.map { "Line \($0) · \(err)" } ?? err
            )
        } else {
            appendLog(.log, "Rendered in \(elapsedMs)ms · \(canvases.count) canvas")
            for entry in logs where entry.level == .net || entry.level == .error {
                AppLogger.log(
                    category: .runtime,
                    level: entry.level == .net ? .network : .error,
                    title: "[\(scriptName)] \(entry.message)"
                )
            }
        }

        return ExecutedWidgetOutput(
            result: RuntimeExecutionResult(
                widget: renderedWidget,
                canvases: canvases,
                logs: logs,
                errorMessage: capturedError,
                errorLine: capturedLine,
                durationMs: elapsedMs
            ),
            canvasImages: images
        )
    }
}
