import Foundation
import Observation
import SwiftUI
import UIKit
import ScritaCore

@MainActor
@Observable
final class StudioViewModel {
    enum WorkspaceTab: String, CaseIterable, Identifiable {
        case chat = "对话"
        case code = "代码"
        case inspector = "检查"
        var id: String { rawValue }
    }

    enum InspectorTab: String, CaseIterable, Identifiable {
        case console = "控制台"
        case network = "请求"
        case sandbox = "沙盒"
        case preflight = "预检"
        var id: String { rawValue }
    }

    var inspectorTab: InspectorTab = .console
    var shareToolSummary = true
    var useFunctionCalling = false
    var localCard: AssistantCard?
    var showAITools = false
    var pendingAssistantAction: StudioAction?

    var toolSummary: String {
        guard runtimeOutput?.containsPrivateData != true else { return "私人预览已隐藏。请先刷新离线预览。" }
        return AssistantTools.summary(family: family, diagnostics: diagnostics, result: runtimeOutput?.result,
                               statuses: runtimeOutput?.requests.map(\.status) ?? [],
                               network: store?.settings.allowLiveNetwork == true && preview.networkEnabled,
                               dialogs: preview.dialogsEnabled, interactions: preview.actionsEnabled)
    }

    var toolbox: AssistantToolbox? {
        guard useFunctionCalling else { return nil }
        guard shareToolSummary, runtimeOutput?.containsPrivateData != true else { return AssistantToolbox() }
        return AssistantToolbox(family: family, diagnostics: diagnostics, result: runtimeOutput?.result,
                                statuses: runtimeOutput?.requests.map(\.status) ?? [],
                                network: store?.settings.allowLiveNetwork == true && preview.networkEnabled,
                                dialogs: preview.dialogsEnabled, interactions: preview.actionsEnabled)
    }

    private var toolContext: String {
        if useFunctionCalling {
            return "\nIf function calling is available, use scrita_read only when necessary. Request all resources in one round. Use scrita_present by itself to ask for a decision. After receiving a tool result, answer directly in prose, code or scrita-ui."
        }
        return shareToolSummary ? "\nScrita tools:\n" + toolSummary : ""
    }

    private var collapsedBeforeCard = false

    func toggleCard(_ card: AssistantCard) {
        guard !isGenerating else { return }
        if localCard == card {
            localCard = nil
            isStageCollapsed = collapsedBeforeCard
        } else {
            if localCard == nil { collapsedBeforeCard = isStageCollapsed }
            localCard = card
            isStageCollapsed = true
        }
    }

    func appendDraft(_ text: String) {
        promptText = promptText.isEmpty ? text : promptText + "\n" + text
    }

    func actionLabel(_ action: StudioAction) -> String {
        if action == .runApp {
            return preview.networkEnabled && store?.settings.allowLiveNetwork == true ? "应用运行 · 联网" : "应用运行 · 离线"
        }
        return action.label
    }

    func perform(_ action: StudioAction) {
        guard !isGenerating else { return }
        ScritaHaptics.selection(enabled: store?.settings.enableHaptics ?? true)
        switch action {
        case .preview, .inline, .circular, .rectangular:
            isStageCollapsed = false
            if let size = action.family { selectFamily(size) }
            else { Task { await runPreview() } }
        case .runApp:
            guard !isRunning else { return }
            isStageCollapsed = false
            Task { await runPreview(mode: .app) }
        case .matrix: showMatrixSheet = true
        case .preflight, .requests, .console:
            inspectorTab = action == .preflight ? .preflight : (action == .requests ? .network : .console)
            workspaceTab = .inspector
        case .settings: showRunSettings = true
        case .system: showSystemSettings = true
        case .code: workspaceTab = .code
        case .report: appendDraft(toolSummary)
        }
    }

    var project: WidgetProject?
    var workspaceTab: WorkspaceTab = .chat
    var family: WidgetFamily = .medium
    var wallpaper: WidgetWallpaper = .minimal
    var wallpaperManuallyChosen = false
    var finish: WidgetFinish = .standard
    var showParameterBar = false
    var showBlueprintGrid = false
    var stageToast: String?
    var isStageCollapsed = false
    var focusPreview = false
    let preview = PreviewSession()
    var isRunning: Bool { preview.isRunning }
    var runtimeOutput: ExecutedWidgetOutput? { preview.output }
    var showRunSettings = false
    var showSystemSettings = false

    var promptText = ""
    var isGenerating = false
    var activePlaceholderId: UUID?
    var liveStreamSnapshot: AIChatStreamSnapshot?
    var isLiveReasoningExpanded = false
    var expandedReasoningIds = Set<UUID>()
    var editingMessageId: UUID?
    var attachedImageData: Data?

    var logFilter: RuntimeLogLevel? = nil
    var pendingCodeInsert: String?
    var undoTrigger = 0
    var redoTrigger = 0
    var searchTargetRange: NSRange?

    var diagnostics: [ScriptableDiagnostic] = []
    var sandboxFiles: [String: String] = [:]
    var sandboxKV: [String: String] = [:]
    var multiSizeOutputs: [WidgetFamily: ExecutedWidgetOutput] = [:]
    var isRenderingMatrix = false
    var posterShareURL: URL?

    var showModelPicker = false
    var connectionHint: String?

    /// Check setup before consuming a typed or dictated draft. Never resend
    /// automatically after selecting a provider or returning from login.
    func submitDraft() {
        guard !isGenerating, !promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let store else { return }
        guard let choice = store.activeProviderAndModel else {
            connectionHint = "还没有可用模型。选好后回到对话再点发送，草稿已保留。"
            showModelPicker = true
            return
        }
        guard store.chatGPT.active?.id == choice.provider.id || KeychainStore.hasKey(for: choice.provider.id) else {
            connectionHint = "请先为" + choice.provider.name + "配置密钥，或切换模型。草稿已保留。"
            showModelPicker = true
            return
        }
        let text = promptText
        promptText = ""
        startPromptTask(text)
    }
    var showExportSheet = false
    var showHistorySheet = false
    var showLogsSheet = false
    var showMatrixSheet = false

    private var store: ScritaStore?
    private var isDark = true
    private var generationTask: Task<Void, Never>?
    private var autoPreviewTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var hasBound = false
    private var matrixID = UUID()

    var codeLineCount: Int {
        guard let code = project?.code, !code.isEmpty else { return 1 }
        return max(1, code.reduce(into: 1) { count, ch in if ch == "\n" { count += 1 } })
    }

    func flashStageToast(_ message: String) {
        toastTask?.cancel()
        withAnimation(.spring(duration: 0.25, bounce: 0.1)) {
            stageToast = message
        }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                if stageToast == message { stageToast = nil }
            }
        }
    }

    func jumpToCodeLine(_ line: Int) {
        guard let code = project?.code, line > 0 else {
            workspaceTab = .code
            return
        }
        let ns = code as NSString
        var currentLine = 1
        var index = 0
        while index < ns.length && currentLine < line {
            let lineRange = ns.lineRange(for: NSRange(location: index, length: 0))
            index = NSMaxRange(lineRange)
            currentLine += 1
        }
        let targetLoc = min(index, max(0, ns.length - 1))
        let targetRange = ns.length > 0 ? ns.lineRange(for: NSRange(location: targetLoc, length: 0)) : NSRange(location: 0, length: 0)
        workspaceTab = .code
        searchTargetRange = targetRange
    }

    var lockWarnings: [ScriptableDiagnostic] {
        guard family.isLockScreen else { return [] }
        return diagnostics.filter { $0.id.hasPrefix("lock-") }
    }

    func draftLockFix() {
        let advice = lockWarnings.map(\.suggestion).joined(separator: "\n")
        appendDraft("请优化\(family.displayName)，保留数据来源和已有交互，隐藏隐私信息。\n" + advice)
        workspaceTab = .chat
        isStageCollapsed = true
        localCard = nil
    }

    var diagnosticIssueCount: Int {
        diagnostics.filter { $0.severity == .error || $0.severity == .warning }.count
    }

    var hasDiagnosticError: Bool {
        diagnostics.contains { $0.severity == .error }
    }

    func bind(store: ScritaStore, projectId: UUID, isDark: Bool) {
        self.store = store
        self.isDark = isDark
        guard !hasBound else { return }
        hasBound = true
        shareToolSummary = store.settings.studio.shareSummary
        useFunctionCalling = store.settings.studio.functionCalling
        preview.actionsEnabled = store.settings.studio.interactions
        preview.dialogsEnabled = store.settings.studio.dialogs

        guard let found = store.projects.first(where: { $0.id == projectId }) else { return }
        self.project = found
        self.family = found.preferredFamily
        if !wallpaperManuallyChosen {
            self.wallpaper = isDark ? .obsidian : .minimal
        }
        self.diagnostics = ScriptableLinter.analyze(code: found.code)

        Task {
            await runPreview()
            if let initialPrompt = store.consumePendingPrompt(for: projectId) {
                self.startPromptTask(initialPrompt)
            }
        }
    }

    func updateColorScheme(isDark: Bool) {
        self.isDark = isDark
        if !wallpaperManuallyChosen {
            self.wallpaper = isDark ? .obsidian : .minimal
        }
        if !isRunning { Task { await runPreview() } }
    }

    func cleanup() {
        preview.reset()
        hasBound = false
        generationTask?.cancel()
        generationTask = nil
        autoPreviewTask?.cancel()
        autoPreviewTask = nil
    }

    func updateCode(_ newValue: String) {
        guard var current = project, current.code != newValue else { return }
        preview.invalidateSource()
        sandboxFiles.removeAll()
        sandboxKV.removeAll()
        current.code = newValue
        project = current
        diagnostics = ScriptableLinter.analyze(code: newValue)
        store?.updateProject(current)

        if store?.settings.autoPreviewOnEdit == true {
            autoPreviewTask?.cancel()
            autoPreviewTask = Task {
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled, store?.settings.autoPreviewOnEdit == true else { return }
                await runPreview()
            }
        }
    }

    func handleWidgetAction(id: String, isOn: Bool?) async {
        guard preview.canPerformAction() else { return }
        ScritaHaptics.light(enabled: store?.settings.enableHaptics ?? true)
        var action: [String: Any] = ["id": id]
        if let isOn { action["isOn"] = isOn }
        await runPreview(mode: .widget, widgetAction: id == "__refresh__" ? nil : action)
    }

    func selectFamily(_ size: WidgetFamily) {
        family = size
        if var updated = project, updated.preferredFamily != size {
            updated.preferredFamily = size
            project = updated
            store?.updateProject(updated)
        }
        Task { await runPreview() }
    }

    func runPreview(mode: PreviewSession.Mode = .automatic, queryParameters: [String: String] = [:],
                    widgetAction: [String: Any]? = nil) async {
        guard let liveProject = project, let store, hasBound else { return }
        if mode != .automatic { autoPreviewTask?.cancel() }
        guard let output = await preview.render(
            project: liveProject, family: family, isDark: isDark, settings: store.settings,
            mode: mode, query: queryParameters, action: widgetAction
        ) else { return }
        let lockChecks = output.result.widget.map {
            ScriptableLinter.lockScreenDiagnostics(widget: $0, family: family)
        } ?? []
        diagnostics = lockChecks + ScriptableLinter.analyze(code: liveProject.code)
        refreshSandboxState()

        if var updated = project {
            updated.lastRenderMs = output.result.durationMs
            project = updated
            if let idx = store.projects.firstIndex(where: { $0.id == updated.id }) {
                store.projects[idx].lastRenderMs = output.result.durationMs
            }
            if !output.containsPrivateData, output.result.errorMessage == nil, output.result.widget != nil {
                WidgetBridgeService.shared.syncSnapshot(project: updated, family: family, isDark: isDark, result: output.result)
            }
        }
    }

    func renderMultiSizeMatrix() async {
        guard let liveProject = project, let store else { return }
        isRenderingMatrix = true
        multiSizeOutputs.removeAll()
        let id = UUID()
        matrixID = id
        defer { if id == matrixID { isRenderingMatrix = false } }
        for fam in WidgetFamily.allCases {
            guard !Task.isCancelled, matrixID == id else { return }
            let out = await ScriptableRuntimeEngine.shared.execute(
                code: liveProject.code,
                scriptName: "\(liveProject.name)_matrix_\(fam.rawValue)",
                family: fam,
                parameter: liveProject.widgetParameter,
                queryParameters: [:],
                isDark: isDark,
                allowLiveNetwork: false,
                timeoutSeconds: min(5, store.settings.scriptTimeoutSeconds)
            )
            guard !Task.isCancelled, matrixID == id else { return }
            multiSizeOutputs[fam] = out
        }
    }

    func handleWidgetTapURL(_ urlStr: String) async {
        guard let store, let params = preview.handleLink(urlStr, allowNetwork: store.settings.allowLiveNetwork) else { return }
        ScritaHaptics.light(enabled: store.settings.enableHaptics)
        await runPreview(mode: .app, queryParameters: params)
    }

    func refreshSandboxState() {
        let state = preview.sandbox
        sandboxFiles = state.files
        sandboxKV = state.kv
    }

    func resetSandbox() {
        preview.reset()
        refreshSandboxState()
        ScritaHaptics.warning(enabled: store?.settings.enableHaptics ?? true)
        Task { await runPreview() }
    }

    func saveManualSnapshot(note: String) {
        guard var current = project else { return }
        let nextV = current.currentVersion + 1
        let finalNote = note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "手动快照" : note.trimmingCharacters(in: .whitespacesAndNewlines)
        current.versions.insert(
            WidgetSnapshot(version: nextV, source: .manualEdit, note: finalNote, code: current.code),
            at: 0
        )
        project = current
        store?.updateProject(current)
        ScritaHaptics.success(enabled: store?.settings.enableHaptics ?? true)
    }

    func restoreSnapshot(_ snapshot: WidgetSnapshot) {
        guard var current = project else { return }
        current.code = snapshot.code
        project = current
        diagnostics = ScriptableLinter.analyze(code: snapshot.code)
        store?.updateProject(current)
        ScritaHaptics.light(enabled: store?.settings.enableHaptics ?? true)
        Task { await runPreview() }
    }

    func applyPreflightAutoFix() {
        guard var current = project else { return }
        let fixed = ScriptableLinter.applyAllSafeFixes(code: current.code)
        guard fixed != current.code else { return }
        current.code = fixed
        project = current
        diagnostics = ScriptableLinter.analyze(code: fixed)
        store?.updateProject(current)
        ScritaHaptics.success(enabled: store?.settings.enableHaptics ?? true)
        flashStageToast("已完成 0-Token 兼容修复")
        Task { await runPreview() }
    }

    /// 0-token instant local theme switcher.
    func applyThemePreset(_ preset: ThemePreset) {
        guard var current = project else { return }
        let updated = WidgetTemplates.replaceThemeBlock(in: current.code, with: preset)
        guard updated != current.code else { return }
        current.code = updated
        project = current
        diagnostics = ScriptableLinter.analyze(code: updated)
        store?.updateProject(current)
        ScritaHaptics.light(enabled: store?.settings.enableHaptics ?? true)
        flashStageToast("主题 · \(preset.name)")
        Task { await runPreview() }
    }

    var estimatedPromptTokens: Int {
        guard let store, let current = project else { return 0 }
        let sys = ScriptablePromptBuilder.systemPrompt(
            extra: store.settings.systemPromptExtra,
            currentCode: current.code,
            targetFamily: family,
            tokenSaver: store.settings.tokenSaverMode,
            userHint: promptText
        ) + toolContext
        let pending = ChatMessage(role: .user, text: promptText)
        let maxHist = store.settings.tokenSaverMode ? 6 : 24
        return TokenEstimator.estimateRequestTokens(systemPrompt: sys, messages: current.messages + [pending], maxHistory: maxHist) + (toolbox?.estimatedDefinitionTokens ?? 0)
    }

    func exportPosterPNG() {
        guard let output = runtimeOutput, let current = project else { return }
        guard !output.containsPrivateData else {
            preview.notice = "预览包含私人数据。请先刷新离线预览再分享。"
            return
        }
        if let url = WidgetThumbnailCache.shared.renderPosterPNG(
            output: output,
            projectName: current.name,
            family: family,
            wallpaper: wallpaper,
            isDark: isDark
        ) {
            posterShareURL = url
            ScritaHaptics.success(enabled: store?.settings.enableHaptics ?? true)
        }
    }

    func attachImageData(_ data: Data) {
        attachedImageData = ImageAttachmentProcessor.compressForVision(data)
    }

    func beginEditing(_ msg: ChatMessage) {
        guard !isGenerating else { return }
        attachedImageData = nil
        editingMessageId = msg.id
        promptText = msg.text
        if let b64 = msg.imageDataBase64, let data = Data(base64Encoded: b64) {
            attachedImageData = data
        }
    }

    func cancelEditing() {
        editingMessageId = nil
        promptText = ""
        attachedImageData = nil
    }

    func stopGeneration() {
        generationTask?.cancel()
        generationTask = nil
    }

    func regenerateLastPrompt() {
        guard !isGenerating, let current = project else { return }
        guard let lastUser = current.messages.last(where: { $0.role == .user }) else { return }
        beginEditing(lastUser)
        let text = lastUser.text
        promptText = ""
        startPromptTask(text)
    }

    func triggerAIFix(errorMessage: String, line: Int?) {
        guard let current = project, let store else { return }
        let fixPrompt = ScriptablePromptBuilder.errorRepairPrompt(
            code: current.code,
            errorMessage: errorMessage,
            errorLine: line,
            family: family,
            recentLogs: runtimeOutput?.result.logs ?? [],
            includeLogs: store.settings.autoAttachLogsOnFix && runtimeOutput?.containsPrivateData != true,
            tokenSaver: store.settings.tokenSaverMode,
            includeCode: false
        )
        startPromptTask(fixPrompt, displayText: "修复运行报错：\(errorMessage)", isFix: true)
    }

    func startPromptTask(_ rawText: String, displayText: String? = nil, isFix: Bool = false) {
        guard !isGenerating, !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        generationTask?.cancel()
        localCard = nil
        generationTask = Task {
            guard !Task.isCancelled else { return }
            await sendPrompt(rawText, displayText: displayText, isFix: isFix)
        }
    }

    private func sendPrompt(_ rawText: String, displayText: String? = nil, isFix: Bool = false) async {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var current = project, let store else { return }

        // Editing branches the model's history only. Keep the live code and the
        // previous conversation intact until the replacement actually succeeds.
        let editID = editingMessageId
        editingMessageId = nil

        let imageB64 = attachedImageData?.base64EncodedString()
        attachedImageData = nil
        workspaceTab = .chat

        guard let sel = store.activeProviderAndModel else {
            current.messages.append(ChatMessage(role: .user, text: displayText ?? trimmed, imageDataBase64: imageB64, baseSnapshotVersion: current.currentVersion))
            current.messages.append(ChatMessage(role: .assistant, text: "尚未选择可用模型。请在「设置 → ChatGPT」登录并授权套餐，或在「AI 服务商」配置模型。"))
            project = current
            store.updateProject(current)
            return
        }

        let isChatGPT = store.chatGPT.active?.id == sel.provider.id
        let apiKey = isChatGPT ? "" : KeychainStore.load(for: sel.provider.id)
        if !isChatGPT && apiKey.isEmpty {
            current.messages.append(ChatMessage(role: .user, text: displayText ?? trimmed, imageDataBase64: imageB64, baseSnapshotVersion: current.currentVersion))
            current.messages.append(ChatMessage(role: .assistant, text: "当前服务商（\(sel.provider.name)）尚未填写 API Key，请前往「设置 → AI 服务商」配置。"))
            project = current
            store.updateProject(current)
            return
        }

        let userMsg = ChatMessage(
            role: .user,
            text: displayText ?? trimmed,
            imageDataBase64: imageB64,
            baseSnapshotVersion: current.currentVersion
        )
        var historyForAI = current.messages
        if let editID, let index = historyForAI.firstIndex(where: { $0.id == editID }) {
            historyForAI.removeSubrange(index...)
        }
        historyForAI.append(ChatMessage(role: .user, text: trimmed, imageDataBase64: imageB64))
        current.messages.append(userMsg)

        let placeholderId = UUID()
        current.messages.append(ChatMessage(id: placeholderId, role: .assistant, text: "…"))
        project = current
        activePlaceholderId = placeholderId
        liveStreamSnapshot = nil
        isLiveReasoningExpanded = store.settings.autoExpandReasoning
        isGenerating = true
        ScritaHaptics.light(enabled: store.settings.enableHaptics)

        defer {
            activePlaceholderId = nil
            liveStreamSnapshot = nil
            isGenerating = false
            generationTask = nil
        }

        let tokenSaver = store.settings.tokenSaverMode
        let maxHistory = tokenSaver ? 6 : 24
        let ragContext = KnowledgeRetriever.promptContext(
            for: trimmed,
            items: store.settings.knowledgeItems,
            maxItems: tokenSaver ? 3 : 5,
            maxTotalChars: tokenSaver ? 1200 : 2400
        )
        let sysPrompt = ScriptablePromptBuilder.systemPrompt(
            extra: store.settings.systemPromptExtra,
            currentCode: current.code,
            targetFamily: family,
            tokenSaver: tokenSaver,
            userHint: trimmed
        ) + (ragContext.isEmpty ? "" : "\n" + ragContext) + toolContext
        let estInTokens = TokenEstimator.estimateRequestTokens(systemPrompt: sysPrompt, messages: historyForAI, maxHistory: maxHistory) + (toolbox?.estimatedDefinitionTokens ?? 0)

        do {
            let onStream: @Sendable (AIChatStreamSnapshot) -> Void = { [weak self] snapshot in
                Task { @MainActor in
                    guard let self, self.activePlaceholderId == placeholderId, self.generationTask != nil else { return }
                    self.liveStreamSnapshot = snapshot
                }
            }
            let result: AIChatResult
            if isChatGPT {
                result = try await store.chatGPT.send(
                    id: sel.provider.id, model: sel.model.id, instructions: sysPrompt,
                    messages: Array(historyForAI.suffix(maxHistory)), effort: store.settings.reasoningEffort,
                    toolbox: toolbox, onStream: onStream
                )
            } else {
                result = try await OpenAICompatibleClient.sendChatResult(
                    baseURL: sel.provider.baseURL, apiKey: apiKey, model: sel.model.id,
                    systemPrompt: sysPrompt, messages: historyForAI,
                    temperature: store.settings.temperature, reasoningEffort: store.settings.reasoningEffort,
                    stream: store.settings.streamSSE, maxHistoryMessages: maxHistory, toolbox: toolbox,
                    onLog: { level, title, detail in
                        AppLogger.log(category: .ai, level: level, title: title, detail: detail)
                    }, onStream: onStream
                )
            }
            try Task.checkCancellation()
            guard let latest = project, latest.messages.contains(where: { $0.id == placeholderId }) else { return }
            let baseCode = current.code
            current = latest
            let unchanged = baseCode == current.code
            if unchanged, let editID,
               let start = current.messages.firstIndex(where: { $0.id == editID }),
               let end = current.messages.firstIndex(where: { $0.id == userMsg.id }), start < end {
                current.messages.removeSubrange(start..<end)
            }
            applyResponse(
                result,
                to: &current,
                placeholderId: placeholderId,
                promptNote: displayText ?? trimmed,
                isFix: isFix,
                autoSnapshot: store.settings.autoSnapshot,
                estimatedInputTokens: estInTokens,
                canApply: unchanged
            )
            project = current
            store.updateProject(current)
            ScritaHaptics.success(enabled: store.settings.enableHaptics)
            if unchanged && current.code != baseCode {
                diagnostics = ScriptableLinter.analyze(code: current.code)
                activePlaceholderId = nil
                await runPreview()
            }
        } catch {
            guard var current = project, let idx = current.messages.firstIndex(where: { $0.id == placeholderId }) else { return }
            if error is CancellationError || (error as? URLError)?.code == .cancelled || Task.isCancelled {
                let partial = AssistantReply(liveStreamSnapshot?.contentText ?? "")
                let prose = partial.stream.proseText
                current.messages[idx].text = "已暂停生成，原代码未改动。" + (prose.isEmpty ? "" : "\n" + prose)
                project = current
                store.updateProject(current)
                return
            }
            let detail = isChatGPT ? ((error as? ChatGPTError) ?? .service).localizedDescription : error.localizedDescription
            var message = "请求失败（\(sel.provider.name) · \(sel.model.label)）：\(detail)"
            if let clientErr = error as? OpenAIClientError, let code = clientErr.statusCode, (code == 401 || code == 403) {
                message += "\n请检查该服务商的 API Key 是否正确。"
            }
            current.messages[idx].text = message
            project = current
            store.updateProject(current)
            ScritaHaptics.warning(enabled: store.settings.enableHaptics)
        }
    }

    private func applyResponse(
        _ result: AIChatResult,
        to current: inout WidgetProject,
        placeholderId: UUID,
        promptNote: String,
        isFix: Bool,
        autoSnapshot: Bool,
        estimatedInputTokens: Int,
        canApply: Bool
    ) {
        let finalResponse = result.content
        let reply = AssistantReply(finalResponse)
        var newVersion: Int?
        var diff: String?
        var applyMode: String?
        if canApply, let applied = reply.applying(to: current.code) {
            applyMode = applied.mode
            diff = ScriptableCodeExtractor.diffSummary(oldCode: current.code, newCode: applied.code)
            if autoSnapshot, current.code != applied.code, current.versions.first?.code != current.code {
                current.versions.insert(WidgetSnapshot(version: current.currentVersion + 1, source: .manualEdit,
                                                      note: "AI 修改前的手动编辑", code: current.code), at: 0)
            }
            let changed = current.code != applied.code
            current.code = applied.code
            if autoSnapshot && changed {
                let nextV = current.currentVersion + 1
                newVersion = nextV
                current.versions.insert(
                    WidgetSnapshot(version: nextV, source: isFix ? .aiFix : .aiGenerated, note: String(promptNote.prefix(28)), code: applied.code),
                    at: 0
                )
            }
        }
        let tokSummary: String
        if let usage = result.usage {
            let modePart = applyMode.map { " · \($0)" } ?? ""
            tokSummary = "in \(usage.promptTokens) / out \(usage.completionTokens)\(modePart)"
        } else {
            let estOut = TokenEstimator.estimateTokens(finalResponse)
            let modePart = applyMode.map { " · \($0)" } ?? ""
            tokSummary = "~\(estimatedInputTokens + estOut) tok\(modePart)"
        }
        if let idx = current.messages.firstIndex(where: { $0.id == placeholderId }) {
            current.messages[idx].text = canApply
                ? reply.displayText(applied: applyMode != nil)
                : "生成期间代码已更改，未覆盖你的编辑。请基于最新代码重试。"
            current.messages[idx].card = canApply ? reply.card : nil
            current.messages[idx].embeds = reply.embeds.isEmpty ? nil : reply.embeds
            current.messages[idx].toolLabels = result.toolLabels.isEmpty ? nil : result.toolLabels
            current.messages[idx].snapshotVersion = newVersion
            current.messages[idx].diffSummary = diff
            current.messages[idx].tokenSummary = tokSummary
            if let reasoning = result.reasoningText, !reasoning.isEmpty {
                current.messages[idx].reasoningText = reasoning
                current.messages[idx].reasoningDurationSeconds = result.reasoningDurationSeconds
            }
        }
    }
}
