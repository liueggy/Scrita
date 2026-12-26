import SwiftUI
import PhotosUI
import ScritaCore

struct StudioView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let projectId: UUID

    enum WorkspaceTab: String, CaseIterable, Identifiable {
        case chat = "对话"
        case code = "代码"
        case debug = "调试"
        var id: String { rawValue }
    }

    @State private var project: WidgetProject?
    @State private var workspaceTab: WorkspaceTab = .chat
    @State private var family: WidgetFamily = .medium
    @State private var wallpaper: WidgetWallpaper = .sunset
    @State private var finish: WidgetFinish = .standard
    @State private var showParameterBar = false
    @State private var isStageCollapsed = false
    @State private var isRunning = false
    @State private var runtimeOutput: ExecutedWidgetOutput?

    @State private var promptText = ""
    @State private var isGenerating = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var attachedImageData: Data?
    @FocusState private var isPromptFocused: Bool

    @State private var logFilter: RuntimeLogLevel? = nil
    @State private var pendingCodeInsert: String?
    @State private var undoTrigger = 0

    @State private var showModelPicker = false
    @State private var showExportSheet = false
    @State private var showHistorySheet = false

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }
    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        Group {
            if let current = project {
                contentBody(project: current)
            } else {
                ProgressView()
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button {
                    showHistorySheet = true
                } label: {
                    HStack(spacing: 6) {
                        Text(project?.name ?? "Scrita")
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text("v\(project?.currentVersion ?? 1)")
                            .font(.caption.monospaced())
                            .foregroundStyle(accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(accent.opacity(0.14), in: Capsule())
                    }
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    store.selectedTab = 2
                    dismiss()
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("设置")

                Button {
                    showHistorySheet = true
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .accessibilityLabel("版本历史")

                Button {
                    showExportSheet = true
                } label: {
                    Label("导出", systemImage: "arrow.up.right")
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline.weight(.semibold))
                }
                .scritaPrimaryButton(tint: accent)
            }
        }
        .onAppear { loadProject() }
        .onChange(of: isPromptFocused) { _, focused in
            withAnimation(.spring(duration: 0.28)) {
                isStageCollapsed = focused
            }
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            Task {
                if let data = try? await newItem?.loadTransferable(type: Data.self) {
                    attachedImageData = data
                }
            }
        }
        .sheet(isPresented: $showModelPicker) {
            ModelPickerSheet {
                store.selectedTab = 2
                dismiss()
            }
        }
        .sheet(isPresented: $showExportSheet) {
            if let project { ExportSheet(project: project) }
        }
        .sheet(isPresented: $showHistorySheet) {
            if let project {
                VersionHistorySheet(project: project) { snapshot in
                    restoreSnapshot(snapshot)
                }
            }
        }
    }

    @ViewBuilder
    private func contentBody(project: WidgetProject) -> some View {
        VStack(spacing: 8) {
            stageSection(project: project)
                .padding(.horizontal, 12)
                .padding(.top, 4)

            if let err = runtimeOutput?.result.errorMessage {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(runtimeOutput?.result.errorLine.map { "Line \($0) · \(err)" } ?? err)
                        .font(.caption.monospaced())
                        .lineLimit(1)
                    Spacer()
                    Button {
                        Task { await triggerAIFix(errorMessage: err, line: runtimeOutput?.result.errorLine) }
                    } label: {
                        Label("修复", systemImage: "sparkles")
                            .font(.caption.weight(.semibold))
                    }
                    .scritaPrimaryButton(tint: accent)
                    .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.red.opacity(0.32), lineWidth: 0.75))
                .padding(.horizontal, 12)
            }

            Picker("工作区", selection: $workspaceTab) {
                ForEach(WorkspaceTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)

            Group {
                switch workspaceTab {
                case .chat:
                    chatBody(project: project)
                case .code:
                    codeBody
                case .debug:
                    debugBody
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            bottomBar
        }
    }

    @ViewBuilder
    private func stageSection(project: WidgetProject) -> some View {
        if isStageCollapsed {
            Button {
                withAnimation(.spring(duration: 0.28)) {
                    isStageCollapsed = false
                    isPromptFocused = false
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "square.grid.2x2.fill")
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(accent, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    Text(family.shortLabel)
                        .font(.caption.weight(.semibold))
                    Text(runtimeOutput?.result.errorMessage == nil ? "正常" : "报错")
                        .font(.caption)
                        .foregroundStyle(runtimeOutput?.result.errorMessage == nil ? Color.green : Color.red)
                    Spacer()
                    Text("展开")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(accent)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .scritaControlCapsule(interactive: true)
            }
            .buttonStyle(.plain)
        } else {
            VStack(spacing: 8) {
                ZStack {
                    ScriptableStageView(
                        output: runtimeOutput,
                        family: family,
                        wallpaper: wallpaper,
                        finish: finish,
                        isRunning: isRunning
                    )
                    VStack {
                        HStack {
                            Text(isGenerating ? "更新中" : family.displayName)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.black.opacity(0.32), in: Capsule())
                            Spacer()
                            Button {
                                finish = finish.next
                            } label: {
                                Text(finish.label)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(.black.opacity(0.32), in: Capsule())
                            }
                        }
                        .padding(10)
                        Spacer()
                    }
                }

                ScritaGlassContainer(spacing: 6) {
                    HStack(spacing: 6) {
                        HStack(spacing: 2) {
                            ForEach(WidgetFamily.primaryStageChoices) { choice in
                                Button {
                                    family = choice
                                    Task { await runPreview() }
                                } label: {
                                    Text(choice == .accessoryRectangular ? "锁屏" : choice.shortLabel)
                                        .font(.caption.weight(.medium))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 6)
                                        .foregroundStyle(family == choice ? accent : .primary)
                                        .background(
                                            family == choice ? accent.opacity(0.14) : Color.clear,
                                            in: Capsule()
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(3)
                        .scritaControlCapsule(interactive: true)

                        Spacer(minLength: 4)

                        Button("壁纸") { wallpaper = wallpaper.next }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .scritaControlCapsule(interactive: true)

                        Button("参数") { showParameterBar.toggle() }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .scritaControlCapsule(interactive: true)

                        Button {
                            Task { await runPreview() }
                        } label: {
                            Image(systemName: "play.fill")
                                .font(.caption)
                                .frame(width: 28, height: 28)
                        }
                        .scritaControlCapsule(interactive: true)
                        .accessibilityLabel("重新运行")

                        Button {
                            withAnimation(.spring(duration: 0.28)) { isStageCollapsed = true }
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.caption.weight(.semibold))
                                .frame(width: 28, height: 28)
                        }
                        .scritaControlCapsule(interactive: true)
                        .accessibilityLabel("折叠预览")
                    }
                }

                if showParameterBar, let binding = parameterBinding {
                    HStack(spacing: 8) {
                        Text("param")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                        TextField("node=tokyo-01", text: binding)
                            .font(.caption.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("应用") {
                            if let project { store.updateProject(project) }
                            Task { await runPreview() }
                        }
                        .font(.caption.weight(.semibold))
                        .scritaPrimaryButton(tint: accent)
                        .controlSize(.small)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .scritaCardSurface(cornerRadius: 12)
                }
            }
        }
    }

    private func chatBody(project: WidgetProject) -> some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(project.messages) { msg in
                    if msg.role == .user {
                        HStack {
                            Spacer(minLength: 44)
                            Text(msg.text)
                                .font(.subheadline)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    } else {
                        HStack {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(msg.text)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                if let ver = msg.snapshotVersion {
                                    HStack(spacing: 8) {
                                        Text("v\(ver)")
                                            .font(.caption.monospaced().weight(.semibold))
                                            .foregroundStyle(accent)
                                        if let diff = msg.diffSummary {
                                            Text(diff)
                                                .font(.caption.monospaced())
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Button("代码") { workspaceTab = .code }
                                            .font(.caption.weight(.medium))
                                        Button("回退") { showHistorySheet = true }
                                            .font(.caption.weight(.medium))
                                    }
                                    .padding(8)
                                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .scritaCardSurface(cornerRadius: 16)
                            Spacer(minLength: 24)
                        }
                    }
                }

                if isGenerating {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("生成中")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 4)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(["霓虹配色", "延迟折线", "锁屏布局"], id: \.self) { chip in
                            Button(chip) {
                                Task { await sendPrompt(chip) }
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .scritaControlCapsule(interactive: true)
                        }
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }

    private var codeBody: some View {
        Group {
            if let binding = codeBinding {
                ScritaCodeEditorView(
                    text: binding,
                    fontSize: store.settings.editorFontSize,
                    wordWrap: store.settings.editorWordWrap,
                    highContrast: store.settings.highContrastCode,
                    isDark: isDark,
                    pendingInsert: pendingCodeInsert,
                    undoTrigger: undoTrigger,
                    onInsertHandled: { pendingCodeInsert = nil }
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(.separator), lineWidth: 0.5))
                .padding(.horizontal, 12)
            }
        }
    }

    private var debugBody: some View {
        let logs = (runtimeOutput?.result.logs ?? []).filter { logFilter == nil || $0.level == logFilter }
        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterChip(title: "全部", level: nil)
                        ForEach(RuntimeLogLevel.allCases, id: \.self) { level in
                            filterChip(title: level.label, level: level)
                        }
                    }
                }
                Button("模拟报错") {
                    Task { await simulateError() }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.red)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.red.opacity(0.12), in: Capsule())
            }
            .padding(.horizontal, 12)

            List(logs) { item in
                HStack(alignment: .top, spacing: 8) {
                    Text(item.timestamp)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                    Circle()
                        .fill(logColor(item.level))
                        .frame(width: 6, height: 6)
                        .padding(.top, 5)
                    Text(item.message)
                        .font(.caption.monospaced())
                        .foregroundStyle(item.level == .error ? Color.red : Color.primary)
                        .textSelection(.enabled)
                }
                .listRowBackground(Color(.secondarySystemGroupedBackground))
            }
            .listStyle(.insetGrouped)
        }
    }

    private func filterChip(title: String, level: RuntimeLogLevel?) -> some View {
        let active = logFilter == level
        return Button(title) { logFilter = level }
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(active ? .white : .secondary)
            .background(active ? AnyShapeStyle(accent) : AnyShapeStyle(Color(.tertiarySystemFill)), in: Capsule())
    }

    private func logColor(_ level: RuntimeLogLevel) -> Color {
        switch level {
        case .log: return .green
        case .warn: return .orange
        case .net: return .cyan
        case .error: return .red
        }
    }

    @ViewBuilder
    private var bottomBar: some View {
        if workspaceTab == .code {
            ScritaGlassContainer(spacing: 6) {
                HStack(spacing: 8) {
                    Button("撤销") { undoTrigger += 1 }
                        .font(.caption.monospaced().weight(.medium))
                    ForEach(["{}", "()", "=>"], id: \.self) { sym in
                        Button(sym) { pendingCodeInsert = sym }
                            .font(.caption.monospaced().weight(.medium))
                    }
                    Spacer()
                    Button {
                        if let project { store.updateProject(project) }
                        Task { await runPreview() }
                    } label: {
                        Label("运行", systemImage: "play.fill")
                            .font(.caption.weight(.semibold))
                    }
                    .scritaPrimaryButton(tint: accent)
                    .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .scritaControlCapsule(interactive: true)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
        } else {
            VStack(spacing: 6) {
                if let attachedImageData, let ui = UIImage(data: attachedImageData) {
                    HStack(spacing: 8) {
                        Image(uiImage: ui)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 28, height: 28)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        Text("参考图")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button { self.attachedImageData = nil } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 12)
                }

                HStack(spacing: 8) {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Image(systemName: "photo")
                            .frame(width: 30, height: 30)
                            .foregroundStyle(attachedImageData != nil ? accent : .secondary)
                    }

                    TextField("描述需求…", text: $promptText)
                        .font(.subheadline)
                        .focused($isPromptFocused)
                        .submitLabel(.send)
                        .onSubmit {
                            let text = promptText
                            promptText = ""
                            Task { await sendPrompt(text) }
                        }

                    Button {
                        showModelPicker = true
                    } label: {
                        HStack(spacing: 4) {
                            Text(store.activeProviderAndModel?.model.label ?? "模型")
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .foregroundStyle(.primary)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                    }
                    .accessibilityLabel("选择模型")

                    Button {
                        let text = promptText
                        promptText = ""
                        Task { await sendPrompt(text) }
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(accent, in: Circle())
                    }
                    .disabled(promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isGenerating)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .scritaControlCapsule(interactive: true)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }

    private var codeBinding: Binding<String>? {
        guard project != nil else { return nil }
        return Binding(
            get: { project?.code ?? "" },
            set: { newValue in
                project?.code = newValue
                if let p = project { store.updateProject(p) }
            }
        )
    }

    private var parameterBinding: Binding<String>? {
        guard project != nil else { return nil }
        return Binding(
            get: { project?.widgetParameter ?? "" },
            set: { project?.widgetParameter = $0 }
        )
    }

    private func loadProject() {
        if let found = store.projects.first(where: { $0.id == projectId }) {
            project = found
            family = found.preferredFamily
            Task { await runPreview() }
        }
    }

    private func runPreview() async {
        guard let project else { return }
        isRunning = true
        let output = await ScriptableRuntimeEngine.shared.execute(
            code: project.code,
            scriptName: project.name,
            family: family,
            parameter: project.widgetParameter,
            isDark: isDark,
            allowLiveNetwork: store.settings.allowLiveNetwork,
            timeoutSeconds: store.settings.scriptTimeoutSeconds
        )
        runtimeOutput = output
        isRunning = false
    }

    private func simulateError() async {
        guard var current = project else { return }
        current.code += "\nconst _broken = undefined.cpu;\n"
        project = current
        await runPreview()
    }

    private func restoreSnapshot(_ snapshot: WidgetSnapshot) {
        guard var current = project else { return }
        current.code = snapshot.code
        project = current
        store.updateProject(current)
        Task { await runPreview() }
    }

    private func triggerAIFix(errorMessage: String, line: Int?) async {
        guard let current = project else { return }
        let fixPrompt = ScriptablePromptBuilder.errorRepairPrompt(
            code: current.code,
            errorMessage: errorMessage,
            errorLine: line,
            family: family,
            recentLogs: runtimeOutput?.result.logs ?? [],
            includeLogs: store.settings.autoAttachLogsOnFix
        )
        await sendPrompt(fixPrompt, isFix: true)
    }

    private func sendPrompt(_ rawText: String, isFix: Bool = false) async {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var current = project else { return }
        guard let sel = store.activeProviderAndModel else { return }
        let apiKey = KeychainStore.load(for: sel.provider.id)

        let imageB64 = attachedImageData?.base64EncodedString()
        attachedImageData = nil

        current.messages.append(ChatMessage(role: .user, text: isFix ? "修复当前运行报错" : trimmed, imageDataBase64: imageB64))
        project = current
        isGenerating = true
        workspaceTab = .chat
        isPromptFocused = false

        var historyForAI = current.messages
        if isFix {
            historyForAI.append(ChatMessage(role: .user, text: trimmed))
        }

        do {
            var assistantText = ""
            let placeholderId = UUID()
            current.messages.append(ChatMessage(id: placeholderId, role: .assistant, text: "…"))
            project = current

            let response = try await OpenAICompatibleClient.sendChat(
                baseURL: sel.provider.baseURL,
                apiKey: apiKey,
                model: sel.model.id,
                systemPrompt: ScriptablePromptBuilder.systemPrompt(extra: store.settings.systemPromptExtra),
                messages: historyForAI,
                temperature: store.settings.temperature,
                stream: store.settings.streamSSE,
                onDelta: { partial in
                    assistantText = partial
                    Task { @MainActor in
                        if let idx = self.project?.messages.firstIndex(where: { $0.id == placeholderId }) {
                            self.project?.messages[idx].text = partial
                        }
                    }
                }
            )

            let finalResponse = response.isEmpty ? assistantText : response
            var newVersion: Int?
            var diff: String?
            if let extracted = ScriptableCodeExtractor.extractJavaScript(from: finalResponse) {
                diff = ScriptableCodeExtractor.diffSummary(oldCode: current.code, newCode: extracted)
                current.code = extracted
                if store.settings.autoSnapshot {
                    let nextV = current.currentVersion + 1
                    newVersion = nextV
                    current.versions.insert(
                        WidgetSnapshot(version: nextV, source: isFix ? .aiFix : .aiGenerated, note: String((isFix ? "AI 修复" : trimmed).prefix(28)), code: extracted),
                        at: 0
                    )
                }
            }
            if let idx = current.messages.firstIndex(where: { $0.id == placeholderId }) {
                current.messages[idx].text = finalResponse.replacingOccurrences(of: #"```[\s\S]*?```"#, with: "代码已更新。", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
                if current.messages[idx].text.isEmpty { current.messages[idx].text = "已更新预览。" }
                current.messages[idx].snapshotVersion = newVersion
                current.messages[idx].diffSummary = diff
            }
            project = current
            store.updateProject(current)
            await runPreview()
        } catch {
            if let idx = current.messages.firstIndex(where: { $0.text == "…" }) {
                current.messages[idx].text = "请求失败：\(error.localizedDescription)\n请先在「设置 → AI 服务商」填入 API Key。"
            } else {
                current.messages.append(ChatMessage(role: .assistant, text: "请求失败：\(error.localizedDescription)"))
            }
            project = current
            store.updateProject(current)
        }
        isGenerating = false
    }
}
