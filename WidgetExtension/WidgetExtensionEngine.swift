import Foundation
import JavaScriptCore
import UIKit
import ScritaCore

enum WidgetExtensionStore {
    static func activeStorage() -> (storage: SharedWidgetStorage, isSharedGroup: Bool) {
        let status = SharedWidgetContainer.resolveAppGroup()
        if let dir = status.containerURL {
            return (SharedWidgetStorage(baseDirectory: dir), true)
        }
        return (SharedWidgetStorage(baseDirectory: SharedWidgetContainer.localFallbackStorageDirectory()), false)
    }

    static func loadAvailableDescriptors() -> [SharedWidgetDescriptor] {
        let (storage, isShared) = activeStorage()
        if isShared, let catalog = storage.loadCatalog(), !catalog.widgets.isEmpty {
            return catalog.widgets
        }
        return SharedWidgetDescriptor.builtInFallbackDescriptors()
    }

    static func descriptor(for id: String?) -> SharedWidgetDescriptor {
        let all = loadAvailableDescriptors()
        if let id, !id.isEmpty, let match = all.first(where: { $0.id == id }) {
            return match
        }
        return all.first ?? SharedWidgetDescriptor.builtInFallbackDescriptors()[0]
    }
}

struct WidgetRenderOutcome {
    let widget: RenderedWidget?
    let canvasImages: [String: UIImage]
    let errorMessage: String?
    let isFromCache: Bool
}

/// Memory-bounded JavaScriptCore runner dedicated to WidgetKit extension limits (~30MB).
enum WidgetExtensionEngine {
    private static let queue = DispatchQueue(label: "com.liueggy.scrita.widget.jsc", qos: .utility)

    @MainActor
    private static func readDeviceInfo() -> [String: String] {
        let device = UIDevice.current
        let wasMonitoring = device.isBatteryMonitoringEnabled
        if !wasMonitoring { device.isBatteryMonitoringEnabled = true }
        let level = device.batteryLevel
        let state = device.batteryState
        let info: [String: String] = [
            "name": device.name,
            "model": device.model,
            "systemName": device.systemName,
            "systemVersion": device.systemVersion,
            "batteryLevel": level >= 0 ? String(format: "%.2f", level) : "-1",
            "isCharging": (state == .charging || state == .full) ? "true" : "false",
            "isDischarging": state == .unplugged ? "true" : "false",
            "isFullyCharged": state == .full ? "true" : "false"
        ]
        if !wasMonitoring { device.isBatteryMonitoringEnabled = false }
        return info
    }

    static func execute(
        descriptor: SharedWidgetDescriptor,
        family: WidgetFamily,
        parameterOverride: String? = nil,
        widgetAction: [String: Any]? = nil,
        isDark: Bool,
        allowNetwork: Bool
    ) async -> WidgetRenderOutcome {
        let deviceInfo = await MainActor.run { readDeviceInfo() }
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
                let outcome = runSync(
                    descriptor: descriptor,
                    family: family,
                    parameterOverride: parameterOverride,
                    widgetAction: resolvedAction,
                    deviceInfo: deviceInfo,
                    isDark: isDark,
                    allowNetwork: allowNetwork
                )
                continuation.resume(returning: outcome)
            }
        }
    }

    private static func runSync(
        descriptor: SharedWidgetDescriptor,
        family: WidgetFamily,
        parameterOverride: String?,
        widgetAction: [String: Any]?,
        deviceInfo: [String: String],
        isDark: Bool,
        allowNetwork: Bool
    ) -> WidgetRenderOutcome {
        let (storage, _) = WidgetExtensionStore.activeStorage()
        let savedState = storage.loadState(for: descriptor.id)
        let effectiveParam: String = {
            if let override = parameterOverride?.trimmingCharacters(in: .whitespacesAndNewlines), !override.isEmpty {
                return override
            }
            return descriptor.widgetParameter
        }()
        let networkAllowed = allowNetwork && descriptor.allowLiveNetwork
        let timeoutSeconds: TimeInterval = 4.0
        let start = Date()
        let http = PreviewHTTP()
        let run = PreviewRun()
        var requestCount = 0

        guard let context = JSContext() else {
            return fallbackOrError(storage: storage, descriptor: descriptor, family: family, isDark: isDark, message: "无法初始化脚本引擎")
        }

        var capturedError: String?
        context.exceptionHandler = { _, exception in
            guard let exception else { return }
            capturedError = exception.toString() ?? "JS Error"
        }

        let logBlock: @convention(block) (String, String) -> Void = { _, _ in }
        let presentBlock: @convention(block) (String) -> String = { _ in #"{"index":-1,"values":[]}"# }
        let systemBlock: @convention(block) (String) -> String = { _ in #"{"error":"桌面组件不支持交互式系统授权"}"# }
        let fetchBlock: @convention(block) (String) -> String = { json in
            let remaining = timeoutSeconds - Date().timeIntervalSince(start)
            guard networkAllowed, remaining > 0.1, requestCount < 4 else {
                return #"{"statusCode":0,"error":"离线或超出桌面请求限制"}"#
            }
            requestCount += 1
            return http.fetch(json, enabled: true, timeout: min(3.0, remaining), run: run) { _ in }.json
        }

        context.setObject(logBlock, forKeyedSubscript: "__scritaLog" as NSString)
        context.setObject(presentBlock, forKeyedSubscript: "__scritaPresent" as NSString)
        context.setObject(systemBlock, forKeyedSubscript: "__scritaSystem" as NSString)
        context.setObject(fetchBlock, forKeyedSubscript: "__scritaFetch" as NSString)
        context.setObject(isDark, forKeyedSubscript: "__scritaIsDark" as NSString)
        context.setObject(descriptor.name, forKeyedSubscript: "__scritaScriptName" as NSString)
        context.setObject(deviceInfo, forKeyedSubscript: "__scritaDevice" as NSString)
        context.setObject(savedState.files, forKeyedSubscript: "__scritaInitialFiles" as NSString)
        context.setObject(savedState.kv, forKeyedSubscript: "__scritaInitialKV" as NSString)

        context.evaluateScript(ScriptableBridgeJS.source)

        let configDict: [String: Any] = [
            "runsInApp": false,
            "runsInWidget": true,
            "runsInActionExtension": false,
            "runsWithSiri": false,
            "scritaNetworkEnabled": networkAllowed,
            "scritaSystemAvailable": false,
            "scritaDeviceLive": true,
            "scritaSystemCapabilities": ["device"],
            "widgetFamily": family.scriptableName
        ]
        let argsDict: [String: Any] = [
            "widgetParameter": effectiveParam,
            "plainTexts": [],
            "urls": [],
            "images": [],
            "fileURLs": [],
            "queryParameters": [:],
            "widgetAction": widgetAction ?? NSNull()
        ]
        context.setObject(configDict, forKeyedSubscript: "config" as NSString)
        context.setObject(argsDict, forKeyedSubscript: "args" as NSString)

        let doneSema = DispatchSemaphore(value: 0)
        let onDone: @convention(block) (JSValue?, Int32) -> Void = { value, _ in
            if let value, !value.isNull, !value.isUndefined {
                let errMsg = value.toString()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !errMsg.isEmpty && errMsg != "null" && errMsg != "undefined" {
                    capturedError = errMsg
                }
            }
            doneSema.signal()
        }
        context.setObject(onDone, forKeyedSubscript: "__scritaDone" as NSString)

        let wrappedScript = """
        (async () => {
        \(descriptor.code)
        })().then(() => {
          __scritaDone("", 0);
        }).catch((err) => {
          __scritaDone(String(err), (err && err.line) || 0);
        });
        """
        context.evaluateScript(wrappedScript)

        if capturedError == nil {
            let remaining = max(0.05, timeoutSeconds - Date().timeIntervalSince(start))
            if doneSema.wait(timeout: .now() + remaining) == .timedOut {
                run.cancel()
                capturedError = "脚本执行超时"
            }
        }

        if let rawVal = context.evaluateScript("typeof __scritaCollectResult === 'function' ? __scritaCollectResult() : '{}'"),
           let rawStr = rawVal.toString(),
           let data = rawStr.data(using: .utf8) {
            struct Payload: Decodable {
                let widget: RenderedWidget?
                let canvases: [String: DrawCanvasPayload]?
                let files: [String: String]?
                let kv: [String: String]?
            }
            if let decoded = try? JSONDecoder().decode(Payload.self, from: data),
               let widget = decoded.widget,
               capturedError == nil {
                let canvases = decoded.canvases ?? [:]
                let images = renderCanvases(canvases, isDark: isDark)
                let newState = SharedWidgetState(
                    files: decoded.files ?? savedState.files,
                    kv: decoded.kv ?? savedState.kv,
                    updatedAt: Date()
                )
                try? storage.saveState(newState, for: descriptor.id)
                let snapshot = SharedWidgetSnapshot(
                    widget: widget,
                    canvases: canvases,
                    family: family,
                    isDark: isDark,
                    renderedAt: Date()
                )
                try? storage.saveSnapshot(snapshot, widgetId: descriptor.id, family: family, isDark: isDark)
                return WidgetRenderOutcome(widget: widget, canvasImages: images, errorMessage: nil, isFromCache: false)
            }
        }

        return fallbackOrError(
            storage: storage,
            descriptor: descriptor,
            family: family,
            isDark: isDark,
            message: capturedError ?? "未输出组件"
        )
    }

    private static func fallbackOrError(
        storage: SharedWidgetStorage,
        descriptor: SharedWidgetDescriptor,
        family: WidgetFamily,
        isDark: Bool,
        message: String
    ) -> WidgetRenderOutcome {
        if let cached = storage.loadSnapshot(widgetId: descriptor.id, family: family, isDark: isDark) {
            return WidgetRenderOutcome(
                widget: cached.widget,
                canvasImages: renderCanvases(cached.canvases, isDark: isDark),
                errorMessage: nil,
                isFromCache: true
            )
        }
        return WidgetRenderOutcome(widget: nil, canvasImages: [:], errorMessage: message, isFromCache: false)
    }

    static func renderCanvases(_ canvases: [String: DrawCanvasPayload], isDark: Bool) -> [String: UIImage] {
        let area = canvases.values.reduce(0.0) { $0 + max(1, $1.width) * max(1, $1.height) }
        guard area <= 500_000, canvases.values.allSatisfy({ $0.width <= 1200 && $0.height <= 1200 }) else {
            return [:]
        }
        var images: [String: UIImage] = [:]
        for (id, canvas) in canvases {
            images[id] = DrawContextRenderer.render(canvas: canvas, isDark: isDark, scale: 2.0)
        }
        return images
    }
}
