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

    var project: WidgetProject?
    var workspaceTab: WorkspaceTab = .chat
    var family: WidgetFamily = .medium
    var wallpaper: WidgetWallpaper = .minimal
    var finish: WidgetFinish = .standard
    var showParameterBar = false
    var isStageCollapsed = false
    var isRunning = false
    var runtimeOutput: ExecutedWidgetOutput?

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
    var showExportSheet = false
    var showHistorySheet = false
    var showLogsSheet = false
    var showMatrixSheet = false

    private var store: ScritaStore?
    private var isDark = true
    private var generationTask: Task<Void, Never>?
    private var autoPreviewTask: Task<Void, Never>?
    private var hasBound = false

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

        guard let found = store.projects.first(where: { $0.id == projectId }) else { return }
        self.project = found
        self.family = found.preferredFamily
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
    }

    func cleanup() {
        generationTask?.cancel()
        generationTask = nil
        autoPreviewTask?.cancel()
        autoPreviewTask = nil
    }

    func updateCode(_ newValue: String) {
        guard var current = project, current.code != newValue else { return }
        current.code = newValue
        project = current
        diagnostics = ScriptableLinter.analyze(code: newValue)
        store?.updateProject(current)

        if store?.settings.autoPreviewOnEdit == true {
            autoPreviewTask?.cancel()
            autoPreviewTask = Task {
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled else { return }
                await runPreview()
            }
        }
    }

    func handleWidgetAction(id: String, isOn: Bool?) async {
        ScritaHaptics.light(enabled: store?.settings.enableHaptics ?? true)
        if id == "__refresh__" {
            await runPreview()
            return
        }
        var action: [String: Any] = ["id": id]
        if let isOn { action["isOn"] = isOn }
        AppLogger.shared.record(
            category: .runtime,
            level: .info,
            title: "原生交互触发：\(project?.name ?? "Widget")",
            detail: "\(action)"
        )
        await runPreview(widgetAction: action)
    }

    func runPreview(queryParameters: [String: String] = [:], widgetAction: [String: Any]? = nil) async {
        guard let liveProject = project, let store else { return }
        isRunning = true
        let output = await ScriptableRuntimeEngine.shared.execute(
            code: liveProject.code,
            scriptName: liveProject.name,
            family: family,
            parameter: liveProject.widgetParameter,
            queryParameters: queryParameters,
            widgetAction: widgetAction,
            isDark: isDark,
            allowLiveNetwork: store.settings.allowLiveNetwork,
            timeoutSeconds: store.settings.scriptTimeoutSeconds
        )
        runtimeOutput = output
        diagnostics = ScriptableLinter.analyze(code: liveProject.code)
        refreshSandboxState()

        if var updated = project {
            updated.lastRenderMs = output.result.durationMs
            project = updated
            if let idx = store.projects.firstIndex(where: { $0.id == updated.id }) {
                store.projects[idx].lastRenderMs = output.result.durationMs
            }
        }
        isRunning = false
    }

    func renderMultiSizeMatrix() async {
        guard let liveProject = project, let store else { return }
        isRenderingMatrix = true
        var results: [WidgetFamily: ExecutedWidgetOutput] = [:]
        for fam in WidgetFamily.allCases {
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
            results[fam] = out
        }
        multiSizeOutputs = results
        isRenderingMatrix = false
    }

    func handleWidgetTapURL(_ urlStr: String) async {
        guard let comps = URLComponents(string: urlStr) else { return }
        var params: [String: String] = [:]
        for item in comps.queryItems ?? [] {
            if let val = item.value { params[item.name] = val }
        }
        guard !params.isEmpty else { return }
        ScritaHaptics.light(enabled: store?.settings.enableHaptics ?? true)
        AppLogger.shared.record(
            category: .runtime,
            level: .info,
            title: "预览交互触发：\(project?.name ?? "Widget")",
            detail: "\(params)"
        )
        await runPreview(queryParameters: params)
    }

    func refreshSandboxState() {
        guard let name = project?.name else { return }
        let state = ScriptableRuntimeEngine.shared.inspectSandboxState(for: name)
        sandboxFiles = state.files
        sandboxKV = state.kv
    }

    func resetSandbox() {
        guard let name = project?.name else { return }
        ScriptableRuntimeEngine.shared.resetState(for: name)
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
        )
        let pending = ChatMessage(role: .user, text: promptText)
        let maxHist = store.settings.tokenSaverMode ? 6 : 24
        return TokenEstimator.estimateRequestTokens(systemPrompt: sys, messages: current.messages + [pending], maxHistory: maxHist)
    }

    func exportPosterPNG() {
        guard let output = runtimeOutput, let current = project else { return }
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

    func simulateError() async {
        guard var current = project else { return }
        current.code += "\nconst _broken = undefined.cpu;\n"
        project = current
        diagnostics = ScriptableLinter.analyze(code: current.code)
        await runPreview()
    }

    func attachImageData(_ data: Data) {
        attachedImageData = ImageAttachmentProcessor.compressForVision(data)
    }

    func beginEditing(_ msg: ChatMessage) {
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
            includeLogs: store.settings.autoAttachLogsOnFix,
            tokenSaver: store.settings.tokenSaverMode
        )
        startPromptTask(fixPrompt, displayText: "修复运行报错：\(errorMessage)", isFix: true)
    }

    func startPromptTask(_ rawText: String, displayText: String? = nil, isFix: Bool = false) {
        generationTask?.cancel()
        generationTask = Task {
            await sendPrompt(rawText, displayText: displayText, isFix: isFix)
        }
    }

    private func sendPrompt(_ rawText: String, displayText: String? = nil, isFix: Bool = false) async {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var current = project, let store else { return }

        if let editId = editingMessageId,
           let editIdx = current.messages.firstIndex(where: { $0.id == editId }) {
            if let baseVer = current.messages[editIdx].baseSnapshotVersion,
               let snap = current.versions.first(where: { $0.version == baseVer }) {
                current.code = snap.code
            }
            current.messages.removeSubrange(editIdx...)
            editingMessageId = nil
        }

        let imageB64 = attachedImageData?.base64EncodedString()
        attachedImageData = nil
        workspaceTab = .chat

        guard let sel = store.activeProviderAndModel else {
            current.messages.append(ChatMessage(role: .user, text: displayText ?? trimmed, imageDataBase64: imageB64, baseSnapshotVersion: current.currentVersion))
            current.messages.append(ChatMessage(role: .assistant, text: "尚未选择可用模型，请先在「设置 → AI 服务商」拉取并启用模型。"))
            project = current
            store.updateProject(current)
            return
        }

        let apiKey = KeychainStore.load(for: sel.provider.id)
        if apiKey.isEmpty {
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
        current.messages.append(userMsg)
        var historyForAI = current.messages
        if isFix, let lastIdx = historyForAI.indices.last {
            historyForAI[lastIdx] = ChatMessage(role: .user, text: trimmed, imageDataBase64: imageB64)
        }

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
        let sysPrompt = ScriptablePromptBuilder.systemPrompt(
            extra: store.settings.systemPromptExtra,
            currentCode: current.code,
            targetFamily: family,
            tokenSaver: tokenSaver,
            userHint: trimmed
        )
        let estInTokens = TokenEstimator.estimateRequestTokens(systemPrompt: sysPrompt, messages: historyForAI, maxHistory: maxHistory)

        do {
            let result = try await OpenAICompatibleClient.sendChatResult(
                baseURL: sel.provider.baseURL,
                apiKey: apiKey,
                model: sel.model.id,
                systemPrompt: sysPrompt,
                messages: historyForAI,
                temperature: store.settings.temperature,
                reasoningEffort: store.settings.reasoningEffort,
                stream: store.settings.streamSSE,
                maxHistoryMessages: maxHistory,
                onLog: { level, title, detail in
                    AppLogger.log(category: .ai, level: level, title: title, detail: detail)
                },
                onStream: { snapshot in
                    Task { @MainActor in
                        guard !Task.isCancelled else { return }
                        self.liveStreamSnapshot = snapshot
                    }
                }
            )
            applyResponse(
                result,
                to: &current,
                placeholderId: placeholderId,
                promptNote: displayText ?? trimmed,
                isFix: isFix,
                autoSnapshot: store.settings.autoSnapshot,
                estimatedInputTokens: estInTokens
            )
            project = current
            diagnostics = ScriptableLinter.analyze(code: current.code)
            store.updateProject(current)
            ScritaHaptics.success(enabled: store.settings.enableHaptics)
            await runPreview()
        } catch is CancellationError {
            handleCancelled(current: &current, placeholderId: placeholderId, promptNote: displayText ?? trimmed, isFix: isFix, autoSnapshot: store.settings.autoSnapshot)
            project = current
            store.updateProject(current)
        } catch let urlErr as URLError where urlErr.code == .cancelled {
            handleCancelled(current: &current, placeholderId: placeholderId, promptNote: displayText ?? trimmed, isFix: isFix, autoSnapshot: store.settings.autoSnapshot)
            project = current
            store.updateProject(current)
        } catch {
            var message = "请求失败（\(sel.provider.name) · \(sel.model.label)）：\(error.localizedDescription)"
            if let clientErr = error as? OpenAIClientError, let code = clientErr.statusCode, (code == 401 || code == 403) {
                message += "\n请检查该服务商的 API Key 是否正确。"
            }
            if let idx = current.messages.firstIndex(where: { $0.id == placeholderId }) {
                current.messages[idx].text = message
            } else {
                current.messages.append(ChatMessage(role: .assistant, text: message))
            }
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
        estimatedInputTokens: Int
    ) {
        let finalResponse = result.content
        var newVersion: Int?
        var diff: String?
        var applyMode: String?
        if let applied = ScriptableCodeExtractor.applyAIResponse(finalResponse, to: current.code) {
            applyMode = applied.mode
            diff = ScriptableCodeExtractor.diffSummary(oldCode: current.code, newCode: applied.code)
            current.code = applied.code
            if autoSnapshot {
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
            let cleaned = finalResponse
                .replacingOccurrences(of: #"```[\s\S]*?```"#, with: "代码已更新。", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            current.messages[idx].text = cleaned.isEmpty ? "已更新预览。" : cleaned
            current.messages[idx].snapshotVersion = newVersion
            current.messages[idx].diffSummary = diff
            current.messages[idx].tokenSummary = tokSummary
            if let reasoning = result.reasoningText, !reasoning.isEmpty {
                current.messages[idx].reasoningText = reasoning
                current.messages[idx].reasoningDurationSeconds = result.reasoningDurationSeconds
            }
        }
    }

    private func handleCancelled(current: inout WidgetProject, placeholderId: UUID, promptNote: String, isFix: Bool, autoSnapshot: Bool) {
        let partialContent = liveStreamSnapshot?.contentText ?? ""
        let partialReasoning = liveStreamSnapshot?.reasoningText ?? ""
        let rSeconds = liveStreamSnapshot?.reasoningSeconds

        if let idx = current.messages.firstIndex(where: { $0.id == placeholderId }) {
            if !partialReasoning.isEmpty {
                current.messages[idx].reasoningText = partialReasoning
                current.messages[idx].reasoningDurationSeconds = rSeconds
            }
            if partialContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                current.messages[idx].text = "已暂停生成。"
            } else if let applied = ScriptableCodeExtractor.applyAIResponse(partialContent, to: current.code) {
                current.code = applied.code
                current.messages[idx].text = "已暂停生成（已保留已接收代码）。"
                if autoSnapshot {
                    let nextV = current.currentVersion + 1
                    current.versions.insert(
                        WidgetSnapshot(version: nextV, source: isFix ? .aiFix : .aiGenerated, note: String(promptNote.prefix(28)), code: applied.code),
                        at: 0
                    )
                    current.messages[idx].snapshotVersion = nextV
                }
            } else {
                let summary = OpenAICompatibleClient.summarizeStreamingContent(partialContent)
                if !summary.proseText.isEmpty {
                    current.messages[idx].text = summary.proseText + "\n\n（已暂停生成）"
                } else {
                    current.messages[idx].text = "已暂停生成。"
                }
            }
        }
    }
}
