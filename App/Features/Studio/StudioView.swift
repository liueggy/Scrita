import SwiftUI
import PhotosUI
import UIKit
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
    @State private var generationTask: Task<Void, Never>?
    @State private var activePlaceholderId: UUID?
    @State private var liveStreamSnapshot: AIChatStreamSnapshot?
    @State private var isLiveReasoningExpanded = false
    @State private var expandedReasoningIds = Set<UUID>()
    @State private var editingMessageId: UUID?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var attachedImageData: Data?
    @FocusState private var isPromptFocused: Bool

    @State private var logFilter: RuntimeLogLevel? = nil
    @State private var pendingCodeInsert: String?
    @State private var undoTrigger = 0

    @State private var showModelPicker = false
    @State private var showExportSheet = false
    @State private var showHistorySheet = false
    @State private var showLogsSheet = false

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }
    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        Group {
            if let current = project {
                contentBody(currentProject: current)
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
                .buttonStyle(.plain)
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
        .onDisappear {
            generationTask?.cancel()
            generationTask = nil
        }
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
        .sheet(isPresented: $showLogsSheet) {
            NavigationStack {
                AppLogsView()
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("关闭") { showLogsSheet = false }
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private func contentBody(currentProject: WidgetProject) -> some View {
        VStack(spacing: 8) {
            stageSection(currentProject: currentProject)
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
                        triggerAIFix(errorMessage: err, line: runtimeOutput?.result.errorLine)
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
                    chatBody(currentProject: currentProject)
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
    private func stageSection(currentProject: WidgetProject) -> some View {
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
                ScriptableStageView(
                    output: runtimeOutput,
                    family: family,
                    wallpaper: wallpaper,
                    finish: finish,
                    isRunning: isRunning,
                    onTapURL: { urlStr in
                        Task { await handleWidgetTapURL(urlStr) }
                    }
                )
                .overlay(alignment: .top) {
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
                            if let liveProject = self.project { store.updateProject(liveProject) }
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

    private func chatBody(currentProject: WidgetProject) -> some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(currentProject.messages) { msg in
                    if msg.role == .user {
                        HStack(alignment: .bottom, spacing: 6) {
                            Spacer(minLength: 24)
                            Button {
                                beginEditing(msg)
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.caption)
                                    .foregroundStyle(editingMessageId == msg.id ? accent : .secondary)
                                    .frame(width: 28, height: 28)
                                    .background(Color(.tertiarySystemFill), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("编辑指令")

                            Text(msg.text)
                                .font(.subheadline)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(
                                    editingMessageId == msg.id ? accent.opacity(0.75) : accent,
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                )
                                .contextMenu {
                                    Button {
                                        beginEditing(msg)
                                    } label: {
                                        Label("编辑并重新发送", systemImage: "pencil")
                                    }
                                    Button {
                                        UIPasteboard.general.string = msg.text
                                    } label: {
                                        Label("复制", systemImage: "doc.on.doc")
                                    }
                                }
                        }
                    } else if msg.id == activePlaceholderId {
                        HStack {
                            streamingAssistantBubble()
                            Spacer(minLength: 24)
                        }
                    } else {
                        let isErrorBubble = msg.text.hasPrefix("请求失败") || msg.text.hasPrefix("当前服务商") || msg.text.hasPrefix("尚未选择可用模型")
                        let isReasoningExpanded = expandedReasoningIds.contains(msg.id)
                        HStack {
                            VStack(alignment: .leading, spacing: 8) {
                                if let reasoning = msg.reasoningText, !reasoning.isEmpty {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Button {
                                            if isReasoningExpanded {
                                                expandedReasoningIds.remove(msg.id)
                                            } else {
                                                expandedReasoningIds.insert(msg.id)
                                            }
                                        } label: {
                                            HStack(spacing: 6) {
                                                Image(systemName: "brain")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                Text(msg.reasoningDurationSeconds.map { "已思考 \($0)s" } ?? "思考过程")
                                                    .font(.caption.weight(.medium))
                                                    .foregroundStyle(.secondary)
                                                Text("· \(reasoning.count) 字")
                                                    .font(.caption.monospacedDigit())
                                                    .foregroundStyle(.tertiary)
                                                Spacer()
                                                Image(systemName: isReasoningExpanded ? "chevron.up" : "chevron.down")
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundStyle(.tertiary)
                                            }
                                            .padding(.horizontal, 10)
                                            .frame(height: 30)
                                            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        }
                                        .buttonStyle(.plain)

                                        if isReasoningExpanded {
                                            ScrollView {
                                                Text(reasoning)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .textSelection(.enabled)
                                                    .frame(maxWidth: .infinity, alignment: .leading)
                                                    .padding(8)
                                            }
                                            .frame(height: 160)
                                            .background(Color(.tertiarySystemFill).opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        }
                                    }
                                }

                                Text(msg.text)
                                    .font(.subheadline)
                                    .foregroundStyle(isErrorBubble ? Color.red : Color.primary)
                                    .textSelection(.enabled)

                                if isErrorBubble {
                                    HStack(spacing: 10) {
                                        Button {
                                            showLogsSheet = true
                                        } label: {
                                            Label("查看日志", systemImage: "doc.text.magnifyingglass")
                                                .font(.caption.weight(.medium))
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)

                                        if msg.text.contains("服务商") || msg.text.contains("可用模型") {
                                            Button {
                                                store.selectedTab = 2
                                                dismiss()
                                            } label: {
                                                Text("前往设置")
                                                    .font(.caption.weight(.medium))
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.small)
                                        }
                                    }
                                }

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

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(["极光渐变", "点击切换视图", "锁屏布局"], id: \.self) { chip in
                            Button(chip) {
                                startPromptTask(chip)
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .scritaControlCapsule(interactive: true)
                            .disabled(isGenerating)
                        }
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }

    @ViewBuilder
    private func streamingAssistantBubble() -> some View {
        let snap = liveStreamSnapshot
        let hasReasoning = !(snap?.reasoningText.isEmpty ?? true)
        let content = snap?.contentText ?? ""

        VStack(alignment: .leading, spacing: 8) {
            if hasReasoning, let snap {
                Button {
                    isLiveReasoningExpanded.toggle()
                } label: {
                    HStack(spacing: 6) {
                        if content.isEmpty {
                            ProgressView().controlSize(.small)
                            Text("深度思考中 · \(max(1, snap.reasoningSeconds))s · \(snap.reasoningText.count) 字")
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        } else {
                            Image(systemName: "brain")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("已思考 \(max(1, snap.reasoningSeconds))s · \(snap.reasoningText.count) 字")
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: isLiveReasoningExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                if isLiveReasoningExpanded {
                    ScrollView {
                        Text(snap.reasoningText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                    }
                    .frame(height: 132)
                    .background(Color(.tertiarySystemFill).opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            } else if content.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在连接模型…")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if !content.isEmpty {
                let summary = OpenAICompatibleClient.summarizeStreamingContent(content)
                if !summary.proseText.isEmpty {
                    Text(summary.proseText)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                }
                if let lines = summary.codeLineCount {
                    HStack(spacing: 8) {
                        if summary.isCodeFenceClosed {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.green)
                        } else {
                            ProgressView().controlSize(.small)
                        }
                        Image(systemName: "curlybraces")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(accent)
                        Text(summary.isCodeFenceClosed ? "代码生成完成 · \(lines) 行" : "正在编写代码 · \(lines) 行")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .scritaCardSurface(cornerRadius: 16)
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

                Button {
                    showLogsSheet = true
                } label: {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                }
                .accessibilityLabel("全局日志")

                Button {
                    let text = logs.map { "[\($0.timestamp)] [\($0.level.label)] \($0.message)" }.joined(separator: "\n")
                    UIPasteboard.general.string = text
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                }
                .accessibilityLabel("复制日志")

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
                        if let liveProject = self.project { store.updateProject(liveProject) }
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
                if editingMessageId != nil {
                    HStack(spacing: 8) {
                        Image(systemName: "pencil")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(accent)
                        Text("编辑已发指令")
                            .font(.caption.weight(.medium))
                        Spacer()
                        Button {
                            cancelEditing()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityLabel("取消编辑")
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(accent.opacity(0.1), in: Capsule())
                }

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

                    TextField(editingMessageId != nil ? "修改指令后重发…" : "描述需求…", text: $promptText)
                        .font(.subheadline)
                        .focused($isPromptFocused)
                        .submitLabel(.send)
                        .onSubmit {
                            guard !isGenerating else { return }
                            let text = promptText
                            promptText = ""
                            startPromptTask(text)
                        }

                    Menu {
                        Picker("思考程度", selection: Binding(
                            get: { store.settings.reasoningEffort },
                            set: { store.settings.reasoningEffort = $0; store.persist() }
                        )) {
                            ForEach(ReasoningEffort.allCases) { effort in
                                Text(effort.menuTitle).tag(effort)
                            }
                        }
                    } label: {
                        let activeEffort = store.settings.reasoningEffort
                        let isCustom = activeEffort != .auto
                        HStack(spacing: 3) {
                            Image(systemName: "brain")
                                .font(.caption.weight(.medium))
                            if let badge = activeEffort.shortBadge {
                                Text(badge)
                                    .font(.caption2.weight(.semibold))
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .foregroundStyle(isCustom ? accent : .secondary)
                        .background(isCustom ? accent.opacity(0.14) : Color(.tertiarySystemFill), in: Capsule())
                    }
                    .accessibilityLabel("思考程度")

                    Button {
                        showModelPicker = true
                    } label: {
                        HStack(spacing: 4) {
                            Text(store.activeProviderAndModel?.model.label ?? "选择模型")
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                                .frame(maxWidth: 112)
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .foregroundStyle(.primary)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                    }
                    .accessibilityLabel("选择模型")

                    if isGenerating {
                        Button {
                            stopGeneration()
                        } label: {
                            Image(systemName: "stop.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(accent, in: Circle())
                        }
                        .accessibilityLabel("暂停生成")
                    } else {
                        Button {
                            let text = promptText
                            promptText = ""
                            startPromptTask(text)
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(accent, in: Circle())
                        }
                        .disabled(promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityLabel("发送")
                    }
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

    private func runPreview(queryParameters: [String: String] = [:]) async {
        guard let liveProject = self.project else { return }
        isRunning = true
        let output = await ScriptableRuntimeEngine.shared.execute(
            code: liveProject.code,
            scriptName: liveProject.name,
            family: family,
            parameter: liveProject.widgetParameter,
            queryParameters: queryParameters,
            isDark: isDark,
            allowLiveNetwork: store.settings.allowLiveNetwork,
            timeoutSeconds: store.settings.scriptTimeoutSeconds
        )
        runtimeOutput = output
        isRunning = false
    }

    private func handleWidgetTapURL(_ urlStr: String) async {
        guard let comps = URLComponents(string: urlStr) else { return }
        var params: [String: String] = [:]
        for item in comps.queryItems ?? [] {
            if let val = item.value {
                params[item.name] = val
            }
        }
        guard !params.isEmpty else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        AppLogger.shared.record(
            category: .runtime,
            level: .info,
            title: "预览交互触发：\(project?.name ?? "Widget")",
            detail: "\(params)"
        )
        await runPreview(queryParameters: params)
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

    private func beginEditing(_ msg: ChatMessage) {
        editingMessageId = msg.id
        promptText = msg.text
        if let b64 = msg.imageDataBase64, let data = Data(base64Encoded: b64) {
            attachedImageData = data
        }
        isPromptFocused = true
    }

    private func cancelEditing() {
        editingMessageId = nil
        promptText = ""
        attachedImageData = nil
        isPromptFocused = false
    }

    private func stopGeneration() {
        generationTask?.cancel()
        generationTask = nil
    }

    private func triggerAIFix(errorMessage: String, line: Int?) {
        guard let current = project else { return }
        let fixPrompt = ScriptablePromptBuilder.errorRepairPrompt(
            code: current.code,
            errorMessage: errorMessage,
            errorLine: line,
            family: family,
            recentLogs: runtimeOutput?.result.logs ?? [],
            includeLogs: store.settings.autoAttachLogsOnFix
        )
        startPromptTask(fixPrompt, displayText: "修复运行报错：\(errorMessage)", isFix: true)
    }

    private func startPromptTask(_ rawText: String, displayText: String? = nil, isFix: Bool = false) {
        generationTask?.cancel()
        generationTask = Task {
            await sendPrompt(rawText, displayText: displayText, isFix: isFix)
        }
    }

    private func sendPrompt(_ rawText: String, displayText: String? = nil, isFix: Bool = false) async {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var current = project else { return }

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
        isPromptFocused = false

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

        defer {
            activePlaceholderId = nil
            liveStreamSnapshot = nil
            isGenerating = false
            generationTask = nil
        }

        do {
            let result = try await OpenAICompatibleClient.sendChatResult(
                baseURL: sel.provider.baseURL,
                apiKey: apiKey,
                model: sel.model.id,
                systemPrompt: ScriptablePromptBuilder.systemPrompt(
                    extra: store.settings.systemPromptExtra,
                    currentCode: current.code,
                    targetFamily: family
                ),
                messages: historyForAI,
                temperature: store.settings.temperature,
                reasoningEffort: store.settings.reasoningEffort,
                stream: store.settings.streamSSE,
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
            try applyResponse(result, to: &current, placeholderId: placeholderId, promptNote: displayText ?? trimmed, isFix: isFix)
            project = current
            store.updateProject(current)
            await runPreview()
        } catch is CancellationError {
            handleCancelled(current: &current, placeholderId: placeholderId, promptNote: displayText ?? trimmed, isFix: isFix)
            project = current
            store.updateProject(current)
        } catch let urlErr as URLError where urlErr.code == .cancelled {
            handleCancelled(current: &current, placeholderId: placeholderId, promptNote: displayText ?? trimmed, isFix: isFix)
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
        }
    }

    private func applyResponse(_ result: AIChatResult, to current: inout WidgetProject, placeholderId: UUID, promptNote: String, isFix: Bool) throws {
        let finalResponse = result.content
        var newVersion: Int?
        var diff: String?
        if let extracted = ScriptableCodeExtractor.extractJavaScript(from: finalResponse) {
            diff = ScriptableCodeExtractor.diffSummary(oldCode: current.code, newCode: extracted)
            current.code = extracted
            if store.settings.autoSnapshot {
                let nextV = current.currentVersion + 1
                newVersion = nextV
                current.versions.insert(
                    WidgetSnapshot(version: nextV, source: isFix ? .aiFix : .aiGenerated, note: String(promptNote.prefix(28)), code: extracted),
                    at: 0
                )
            }
        }
        if let idx = current.messages.firstIndex(where: { $0.id == placeholderId }) {
            let cleaned = finalResponse
                .replacingOccurrences(of: #"```[\s\S]*?```"#, with: "代码已更新。", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            current.messages[idx].text = cleaned.isEmpty ? "已更新预览。" : cleaned
            current.messages[idx].snapshotVersion = newVersion
            current.messages[idx].diffSummary = diff
            if let reasoning = result.reasoningText, !reasoning.isEmpty {
                current.messages[idx].reasoningText = reasoning
                current.messages[idx].reasoningDurationSeconds = result.reasoningDurationSeconds
            }
        }
    }

    private func handleCancelled(current: inout WidgetProject, placeholderId: UUID, promptNote: String, isFix: Bool) {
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
            } else if let extracted = ScriptableCodeExtractor.extractJavaScript(from: partialContent) {
                current.code = extracted
                current.messages[idx].text = "已暂停生成（已保留已接收代码）。"
                if store.settings.autoSnapshot {
                    let nextV = current.currentVersion + 1
                    current.versions.insert(
                        WidgetSnapshot(version: nextV, source: isFix ? .aiFix : .aiGenerated, note: String(promptNote.prefix(28)), code: extracted),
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
