import Foundation
import Observation
import ScritaCore
import WebKit

/// Scoped to one open editor or template sheet. A new session owns a new
/// JavaScript sandbox, HTTP cookie store and independent website data store.
@MainActor
@Observable
final class PreviewSession {
    enum Mode { case automatic, widget, app }

    private var engine = ScriptableRuntimeEngine()
    private var source: String?
    private var active: PreviewRun?
    private var generation = UUID()
    private var presented: PreviewPrompt?
    private var reply: (index: Int, values: [String])?
    private(set) var websiteData = WKWebsiteDataStore.nonPersistent()
    private(set) var output: ExecutedWidgetOutput?
    private var outputFamily: WidgetFamily?
    private(set) var mode = Mode.automatic
    var prompt: PreviewPrompt?
    var notice: String?
    var networkEnabled = false
    var dialogsEnabled = true
    var actionsEnabled = true

    var isRunning: Bool { active != nil }
    var sandbox: (files: [String: String], kv: [String: String]) { engine.inspectSandboxState() }

    func stop() {
        generation = UUID()
        active?.cancel()
        active = nil
        prompt = nil
        presented = nil
        reply = nil
    }

    func reset() {
        stop()
        source = nil
        engine = ScriptableRuntimeEngine()
        websiteData = .nonPersistent()
        output = nil
        outputFamily = nil
        notice = nil
        networkEnabled = false
    }

    func invalidateSource() {
        if source != nil { reset() }
    }

    func complete(index: Int, values: [String] = []) {
        reply = (index, values)
        prompt = nil
    }

    // Resume only once the sheet has finished dismissing. Consecutive await
    // calls can otherwise try to present while UIKit is still transitioning.
    func didDismiss() {
        guard let form = presented else { reply = nil; return }
        let result = reply
        presented = nil
        reply = nil
        active?.respond(to: form, index: result?.index ?? -1, values: result?.values ?? [])
    }

    // Widget action IDs and links originate in script-rendered content
    // and can carry data into the next, potentially online, invocation.
    func canPerformAction() -> Bool {
        guard actionsEnabled, !isRunning else { return false }
        guard output?.containsPrivateData != true else {
            notice = "预览包含私人数据。请先刷新离线预览再使用链接或控件。"
            return false
        }
        return true
    }

    func handleLink(_ raw: String, allowNetwork: Bool) -> [String: String]? {
        guard canPerformAction() else { return nil }
        switch PreviewLink(raw) {
        case .run(let params): return params
        case .web(let url):
            guard dialogsEnabled else { notice = "脚本表单与网页已关闭。"; return nil }
            guard allowNetwork && networkEnabled else {
                notice = "网页已拦截。请先开启实时网络。"
                return nil
            }
            prompt = PreviewPrompt(web: url)
        case nil:
            notice = "预览只支持 HTTPS 网页和 Scriptable 运行链接。"
        }
        return nil
    }

    @discardableResult
    func render(project: WidgetProject, family: WidgetFamily, isDark: Bool,
                settings: AppSettings, mode: Mode, query: [String: String] = [:],
                action: [String: Any]? = nil) async -> ExecutedWidgetOutput? {
        // A replacement script must never inherit a previous script's credentials.
        if let source, source != project.code { reset() }
        stop()
        source = project.code
        if family != outputFamily { output = nil }
        let token = generation
        self.mode = mode
        let canPresent = mode != .automatic && dialogsEnabled
        let run = PreviewRun { [weak self] form in
            Task { @MainActor in
                guard let self, self.generation == token, let run = self.active else { return }
                guard canPresent else { run.respond(to: form, index: -1); return }
                self.presented = form
                self.prompt = form
            }
        }
        active = run
        var allowed = settings.studio.system
        if !settings.enableHaptics { allowed.remove(.haptics) }
        let online = mode != .automatic && settings.allowLiveNetwork && networkEnabled
        let policy = PreviewSystemPolicy(allowed: allowed, interactive: canPresent && mode == .app, online: online)
        let device = mode != .automatic && allowed.contains(.device) ? NativeSystem.deviceSnapshot() : [:]
        let result = await engine.execute(
            code: project.code, scriptName: project.name, family: family,
            parameter: project.widgetParameter, queryParameters: query, widgetAction: action,
            isDark: isDark, allowLiveNetwork: online,
            timeoutSeconds: settings.scriptTimeoutSeconds, runsInApp: mode == .app,
            device: device, systemPolicy: policy, run: run
        )
        guard generation == token else { return nil }
        stop()
        outputFamily = family
        output = result
        return result
    }
}
