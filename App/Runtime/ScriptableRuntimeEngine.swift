import Foundation
import JavaScriptCore
import UIKit
import ScritaCore

struct ExecutedWidgetOutput {
    let result: RuntimeExecutionResult
    let canvasImages: [String: UIImage]
    var requests: [PreviewTrace] = []
    var containsPrivateData = false
}

final class ScriptableRuntimeEngine: @unchecked Sendable {
    // Thumbnails and matrix renders never read or write the Studio sandbox.
    static let shared = ScriptableRuntimeEngine(retainState: false)
    private let queue = DispatchQueue(label: "com.liueggy.scrita.jsc", qos: .userInitiated)
    private let stateLock = NSLock()
    private let retainState: Bool
    private let http = PreviewHTTP()
    private var files: [String: String] = [:]
    private var kv: [String: String] = [:]
    private var maskedFiles: [String: String] = [:]

    init(retainState: Bool = true) { self.retainState = retainState }

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df
    }()

    func inspectSandboxState() -> (files: [String: String], kv: [String: String]) {
        stateLock.lock()
        defer { stateLock.unlock() }
        return (maskedFiles, kv.mapValues { _ in "••••••" })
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
        timeoutSeconds: Int,
        runsInApp: Bool = false,
        device: [String: String] = [:],
        systemPolicy: PreviewSystemPolicy = PreviewSystemPolicy(),
        run: PreviewRun = PreviewRun()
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
                    timeoutSeconds: timeoutSeconds,
                    runsInApp: runsInApp,
                    device: device,
                    systemPolicy: systemPolicy,
                    run: run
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
        timeoutSeconds: Int,
        runsInApp: Bool,
        device: [String: String],
        systemPolicy: PreviewSystemPolicy,
        run: PreviewRun
    ) -> ExecutedWidgetOutput {
        guard !run.isCancelled else {
            return ExecutedWidgetOutput(result: RuntimeExecutionResult(errorMessage: "已停止"), canvasImages: [:])
        }
        let start = Date()
        var access = systemPolicy
        var logs: [RuntimeLogEntry] = []
        var requests: [PreviewTrace] = []
        var interactionDuration: TimeInterval = 0
        var secrets = Set(kv.values.filter { !$0.isEmpty })
        func redacted(_ text: String) -> String {
            secrets.reduce(text) { $0.replacingOccurrences(of: $1, with: "••••••") }
        }
        func appendLog(_ level: RuntimeLogLevel, _ message: String) {
            guard !access.privateRead, logs.count < 300 else { return }
            let safe = String(redacted(message).prefix(2048))
            logs.append(RuntimeLogEntry(level: level, timestamp: Self.timeFormatter.string(from: Date()), message: safe))
        }

        appendLog(.log, "JSC · \(runsInApp ? "应用" : "组件") · \(family.scriptableName) · \(allowLiveNetwork ? "联网" : "离线")")
        if !queryParameters.isEmpty { appendLog(.log, "收到 \(queryParameters.count) 个查询参数") }
        if widgetAction != nil { appendLog(.log, "收到组件操作") }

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
                capturedLine = max(1, Int(lineVal.toInt32()) - 1)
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

        context.setObject(device, forKeyedSubscript: "__scritaDevice" as NSString)
        let system: @convention(block) (String) -> String = { json in
            func failure(_ text: String) -> String {
                let data = try? JSONEncoder().encode(["error": text])
                return data.map { String(decoding: $0, as: UTF8.self) } ?? #"{"error":"系统操作未完成"}"#
            }
            guard runsInApp, !run.isCancelled, let request = PreviewSystemRequest.parse(json) else {
                return failure("请使用应用运行，并检查系统接口参数。")
            }
            if let error = access.check(request) { return failure(error) }
            guard !request.readsPrivateData || !allowLiveNetwork else { return failure("请关闭实时网络。") }
            let began = Date()
            let reply = run.ask(PreviewPrompt(system: request))
            interactionDuration += Date().timeIntervalSince(began)
            guard let answer = try? JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any],
                  answer["index"] as? Int == 0, let payload = (answer["values"] as? [String])?.first,
                  let envelope = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] else {
                return failure("已取消系统请求。")
            }
            if envelope["data"] != nil {
                appendLog(.log, "已允许一次 · " + request.accessTitle)
                if request.readsPrivateData { appendLog(.log, "本次私人数据不会写入控制台或脚本沙盒。") }
                access.markDelivered(request)
            }
            return payload
        }
        context.setObject(system, forKeyedSubscript: "__scritaSystem" as NSString)

        // JS waits on the worker while SwiftUI presents a form on the main actor.
        let present: @convention(block) (String) -> String = { json in
            guard let prompt = PreviewPrompt.parse(json, allowWeb: allowLiveNetwork) else {
                appendLog(.warn, "已阻止网页或无效表单，请检查实时网络和 HTTPS 地址")
                return #"{"index":-1,"values":[]}"#
            }
            let began = Date()
            let reply = run.ask(prompt)
            interactionDuration += Date().timeIntervalSince(began)
            if let obj = try? JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any],
               let values = obj["values"] as? [String] {
                for (field, value) in zip(prompt.fields, values) where field.secure && !value.isEmpty {
                    secrets.insert(value)
                }
            }
            return reply
        }
        context.setObject(present, forKeyedSubscript: "__scritaPresent" as NSString)

        let fetchBlock: @convention(block) (String) -> String = { json in
            let remaining = Double(timeoutSeconds) - Date().timeIntervalSince(start) + interactionDuration
            guard remaining > 0, requests.count < 24, !run.isCancelled, !access.privateRead else {
                return #"{"statusCode":0,"error":"已停止或超过本次运行的请求预算"}"#
            }
            return self.http.fetch(json, enabled: allowLiveNetwork, timeout: remaining, run: run) { trace in
                requests.append(trace)
                appendLog(.net, trace.summary)
            }.json
        }
        context.setObject(fetchBlock, forKeyedSubscript: "__scritaFetch" as NSString)

        stateLock.lock()
        let initialFiles = files
        let initialKV = kv
        stateLock.unlock()
        context.setObject(initialFiles, forKeyedSubscript: "__scritaInitialFiles" as NSString)
        context.setObject(initialKV, forKeyedSubscript: "__scritaInitialKV" as NSString)

        // Inject Scriptable bridge shim
        context.evaluateScript(ScriptableBridgeJS.source)

        // Inject config & args globals
        let configDict: [String: Any] = [
            "runsInApp": runsInApp,
            "scritaNetworkEnabled": allowLiveNetwork,
            "scritaSystemAvailable": runsInApp && access.interactive,
            "scritaDeviceLive": !device.isEmpty,
            "scritaSystemCapabilities": access.allowed.map(\.rawValue).sorted(),
            "runsInWidget": !runsInApp,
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
        let onDone: @convention(block) (JSValue?, Int32) -> Void = { value, line in
            if line > 0 { capturedLine = max(1, Int(line) - 1) }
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
          __scritaDone("", 0);
        }).catch((err) => {
          __scritaDone(String(err), (err && err.line) || 0);
        });
        """

        context.evaluateScript(wrappedScript)
        if capturedError == nil {
            let remaining = max(0, Double(timeoutSeconds) - Date().timeIntervalSince(start) + interactionDuration)
            let deadline = Date().addingTimeInterval(remaining)
            while !run.isCancelled && doneSema.wait(timeout: .now() + 0.05) == .timedOut {
                if Date() >= deadline {
                    capturedError = "脚本执行超时（\(timeoutSeconds)s）"
                    appendLog(.error, capturedError!)
                    break
                }
            }
        }
        if run.isCancelled { capturedError = "运行已停止或交互超时" }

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
            do {
                let decoded = try JSONDecoder().decode(Payload.self, from: data)
                renderedWidget = decoded.widget
                canvases = decoded.canvases ?? [:]
                let area = canvases.values.reduce(0.0) { $0 + max(1, $1.width) * max(1, $1.height) }
                if area <= 2_000_000 && canvases.values.allSatisfy({ $0.width <= 4096 && $0.height <= 4096 }) {
                    for (id, canvas) in canvases {
                        images[id] = DrawContextRenderer.render(canvas: canvas, isDark: isDark)
                    }
                } else {
                    capturedError = "绘图尺寸过大，请缩小 DrawContext"
                }
                if retainState && capturedError == nil && !run.isCancelled && !access.privateRead {
                    let safeFiles = (decoded.files ?? [:]).mapValues { redacted(String($0.prefix(2048))) }
                    stateLock.lock()
                    maskedFiles = safeFiles
                    files = decoded.files ?? [:]
                    kv = decoded.kv ?? [:]
                    stateLock.unlock()
                }
            } catch {
                if capturedError == nil { capturedError = "组件结构无效，请检查节点属性与类型" }
            }
        }

        let elapsedMs = max(1, Int((Date().timeIntervalSince(start) - interactionDuration) * 1000))
        if access.privateRead { capturedLine = nil }
        if let failure = capturedError {
            capturedError = access.privateRead ? "脚本读取私人数据后发生错误，详情已隐藏。" : redacted(failure)
            if !run.isCancelled {
                // Do not persist JS exception text, query parameters, form fields or response bodies.
                AppLogger.log(category: .runtime, level: .error, title: "脚本运行错误：\(scriptName)",
                              detail: capturedLine.map { "Line \($0)" })
            }
        } else {
            appendLog(.log, renderedWidget == nil ? "运行结束，未输出组件" : "渲染完成 · \(elapsedMs)ms · \(canvases.count) 张画布")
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
            canvasImages: images,
            requests: requests,
            containsPrivateData: access.privateRead
        )
    }
}
