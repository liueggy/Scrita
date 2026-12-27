import SwiftUI
import PhotosUI
import UIKit
import ScritaCore

struct StudioChatPane: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var vm: StudioViewModel
    let accent: Color
    var isPromptFocused: FocusState<Bool>.Binding
    var onOpenSettings: () -> Void

    @State private var selectedPhotoItem: PhotosPickerItem?

    private var isDark: Bool { colorScheme == .dark }

    private let starters: [(icon: String, title: String, prompt: String)] = [
        ("circle.grid.3x3.fill", "点阵仪表", "改造成 Nothing 点阵风系统监控，展示延迟与 CPU/内存点阵条，支持点击切换节点。"),
        ("checkmark.circle", "每日打卡", "改造成支持 iOS 17 原生按钮 +1 打卡的每日习惯卡片，并持久化状态。"),
        ("calendar", "今日日程", "读取 CalendarEvent.today() 与 Reminder.allIncomplete() 展示接下来的日程和待办。"),
        ("timer", "极简倒数", "做一个暖纸风极简倒数日，大号等宽数字显示剩余天数与点阵进度条。")
    ]

    private let lazyHints: [(title: String, hint: String)] = [
        ("Nothing 点阵风", "使用纯黑/暖白纯色背景、点阵大数字与单个红色强调色，无渐变。"),
        ("Lovable 暖纸风", "使用暖米白纸感底色 #F7F4ED、深炭文字 #1C1C1C 与柔和细边框，无渐变。"),
        ("iOS 17 原生按钮", "使用 addButton / addToggle / setAction 并同时兼容 queryParameters。"),
        ("锁屏适配", "适配 accessoryCircular / accessoryRectangular / accessoryInline。"),
        ("离线缓存接口", "使用 Request 拉取 JSON，try/catch 后回退 FileManager 本地缓存。")
    ]

    var body: some View {
        VStack(spacing: 0) {
            chatScrollView
            composerBar
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
                .padding(.top, 4)
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            Task {
                if let data = try? await newItem?.loadTransferable(type: Data.self) {
                    vm.attachImageData(data)
                }
            }
        }
    }

    private var chatScrollView: some View {
        let messages = vm.project?.messages ?? []
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    if messages.isEmpty {
                        emptyStarters
                    } else {
                        ForEach(messages) { msg in
                            messageRow(msg, isLastMessage: msg.id == messages.last?.id)
                                .id(msg.id)
                        }
                    }

                    quickActionChips
                        .padding(.top, 4)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            .onChange(of: messages.count) { _, _ in
                if let lastId = messages.last?.id {
                    withAnimation(.easeOut(duration: 0.22)) {
                        proxy.scrollTo(lastId, anchor: .bottom)
                    }
                }
            }
        }
    }

    private var emptyStarters: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("快速开始")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
                .padding(.top, 6)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(starters, id: \.title) { item in
                    Button {
                        vm.startPromptTask(item.prompt, displayText: item.title)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: item.icon)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(accent)
                            Text(item.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .scritaCardSurface(cornerRadius: 14)
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.isGenerating)
                }
            }
        }
    }

    @ViewBuilder
    private func messageRow(_ msg: ChatMessage, isLastMessage: Bool) -> some View {
        if msg.role == .user {
            HStack(alignment: .bottom, spacing: 6) {
                Spacer(minLength: 24)
                Button {
                    vm.beginEditing(msg)
                    isPromptFocused.wrappedValue = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.caption)
                        .scritaIconCircle(size: 28, active: vm.editingMessageId == msg.id, accent: accent)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("编辑指令")

                VStack(alignment: .trailing, spacing: 6) {
                    if let b64 = msg.imageDataBase64,
                       let data = Data(base64Encoded: b64),
                       let ui = UIImage(data: data) {
                        Image(uiImage: ui)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 140, height: 90)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    Text(msg.text)
                        .font(.subheadline)
                        .foregroundStyle(ScritaTheme.inkOnPrimary(isDark: isDark))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            vm.editingMessageId == msg.id
                                ? ScritaTheme.inkPrimary(isDark: isDark).opacity(0.75)
                                : ScritaTheme.inkPrimary(isDark: isDark),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                }
                .contextMenu {
                    Button {
                        vm.beginEditing(msg)
                        isPromptFocused.wrappedValue = true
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
        } else if msg.id == vm.activePlaceholderId {
            HStack {
                streamingAssistantBubble()
                Spacer(minLength: 24)
            }
        } else {
            assistantBubble(msg, isLastMessage: isLastMessage)
        }
    }

    private func assistantBubble(_ msg: ChatMessage, isLastMessage: Bool) -> some View {
        let isErrorBubble = msg.text.hasPrefix("请求失败") || msg.text.hasPrefix("当前服务商") || msg.text.hasPrefix("尚未选择可用模型")
        let isReasoningExpanded = vm.expandedReasoningIds.contains(msg.id)
        return HStack {
            VStack(alignment: .leading, spacing: 8) {
                if let reasoning = msg.reasoningText, !reasoning.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Button {
                            if isReasoningExpanded {
                                vm.expandedReasoningIds.remove(msg.id)
                            } else {
                                vm.expandedReasoningIds.insert(msg.id)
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
                            .background(ScritaTheme.subtleFill(isDark: isDark), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                            .background(ScritaTheme.subtleFill(isDark: isDark).opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }

                markdownText(msg.text)
                    .font(.subheadline)
                    .foregroundStyle(isErrorBubble ? Color.red : ScritaTheme.inkPrimary(isDark: isDark))
                    .textSelection(.enabled)

                if isErrorBubble {
                    HStack(spacing: 8) {
                        Button {
                            vm.showLogsSheet = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.text.magnifyingglass")
                                Text("日志")
                            }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                            .padding(.horizontal, 10)
                            .frame(height: 28)
                            .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        if msg.text.contains("服务商") || msg.text.contains("可用模型") {
                            Button {
                                onOpenSettings()
                            } label: {
                                Text("前往设置")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .frame(height: 28)
                                    .background(accent, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if msg.snapshotVersion != nil || msg.tokenSummary != nil {
                    HStack(spacing: 8) {
                        if let ver = msg.snapshotVersion {
                            Text("v\(ver)")
                                .font(.caption2.monospaced().weight(.semibold))
                                .foregroundStyle(accent)
                        }
                        if let diff = msg.diffSummary {
                            Text(diff)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        if let tok = msg.tokenSummary {
                            Text(tok)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if msg.snapshotVersion != nil {
                            Button("代码") { vm.workspaceTab = .code }
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(accent)
                            Button("对比") { vm.showHistorySheet = true }
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(ScritaTheme.subtleFill(isDark: isDark), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                if isLastMessage && !vm.isGenerating {
                    HStack(spacing: 14) {
                        Button {
                            UIPasteboard.general.string = msg.text
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.on.doc")
                                Text("复制")
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)

                        Button {
                            vm.regenerateLastPrompt()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                Text("重试")
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .scritaCardSurface(cornerRadius: 16)
            Spacer(minLength: 24)
        }
    }

    private func markdownText(_ raw: String) -> Text {
        if let attr = try? AttributedString(markdown: raw, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            return Text(attr)
        }
        return Text(raw)
    }

    @ViewBuilder
    private func streamingAssistantBubble() -> some View {
        let snap = vm.liveStreamSnapshot
        let hasReasoning = !(snap?.reasoningText.isEmpty ?? true)
        let content = snap?.contentText ?? ""

        VStack(alignment: .leading, spacing: 8) {
            if hasReasoning, let snap {
                Button {
                    vm.isLiveReasoningExpanded.toggle()
                } label: {
                    HStack(spacing: 6) {
                        if content.isEmpty {
                            ProgressView().controlSize(.small)
                            Text("思考中 · \(max(1, snap.reasoningSeconds))s · \(snap.reasoningText.count) 字")
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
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
                        Image(systemName: vm.isLiveReasoningExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(ScritaTheme.subtleFill(isDark: isDark), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                if vm.isLiveReasoningExpanded {
                    ScrollView {
                        Text(snap.reasoningText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                    }
                    .frame(height: 132)
                    .background(ScritaTheme.subtleFill(isDark: isDark).opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                .background(ScritaTheme.subtleFill(isDark: isDark), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if !content.isEmpty {
                let summary = OpenAICompatibleClient.summarizeStreamingContent(content)
                if !summary.proseText.isEmpty {
                    markdownText(summary.proseText)
                        .font(.subheadline)
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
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
                        Text(summary.isCodeFenceClosed ? "代码完成 · \(lines) 行" : "编写中 · \(lines) 行")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(ScritaTheme.subtleFill(isDark: isDark), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .scritaCardSurface(cornerRadius: 16)
    }

    private var quickActionChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(ThemePreset.all) { preset in
                        Button("\(preset.name) · 0 tok") {
                            vm.applyThemePreset(preset)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "circle.lefthalf.filled")
                            .font(.caption2)
                        Text("换配色")
                    }
                    .scritaChipSurface(active: false, height: 30)
                }
                .buttonStyle(.plain)
                .disabled(vm.isGenerating)

                Menu {
                    ForEach(lazyHints, id: \.title) { item in
                        Button(item.title) {
                            let cur = vm.promptText.trimmingCharacters(in: .whitespacesAndNewlines)
                            vm.promptText = cur.isEmpty ? item.hint : "\(cur)\n\(item.hint)"
                            isPromptFocused.wrappedValue = true
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.caption2.weight(.bold))
                        Text("参考")
                    }
                    .scritaChipSurface(active: false, height: 30)
                }
                .buttonStyle(.plain)
                .disabled(vm.isGenerating)

                ForEach(["锁屏布局", "精简排版"], id: \.self) { chip in
                    Button {
                        vm.startPromptTask(chip)
                    } label: {
                        Text(chip)
                            .scritaChipSurface(active: false, height: 30)
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.isGenerating)
                }
            }
        }
    }

    private var composerBar: some View {
        VStack(spacing: 6) {
            if vm.editingMessageId != nil {
                HStack(spacing: 8) {
                    Image(systemName: "pencil")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accent)
                    Text("编辑已发指令")
                        .font(.caption.weight(.medium))
                    Spacer()
                    Button {
                        vm.cancelEditing()
                        isPromptFocused.wrappedValue = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("取消编辑")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(accent.opacity(0.10), in: Capsule())
            }

            if let data = vm.attachedImageData, let ui = UIImage(data: data) {
                HStack(spacing: 8) {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 28, height: 28)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    Text("参考图（已压缩）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button { vm.attachedImageData = nil } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
            }

            let hasAttachment = vm.attachedImageData != nil
            HStack(alignment: .center, spacing: 6) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Image(systemName: "photo")
                        .font(.subheadline)
                        .frame(width: 32, height: 32, alignment: .center)
                        .foregroundStyle(hasAttachment ? accent : .secondary)
                }

                TextField(vm.editingMessageId != nil ? "修改指令后重发…" : "描述需求…", text: $vm.promptText, axis: .vertical)
                    .font(.subheadline)
                    .lineLimit(1...4)
                    .focused(isPromptFocused)
                    .padding(.vertical, 5)
                    .frame(minHeight: 32, alignment: .center)

                Menu {
                    Picker("思考程度", selection: Binding(
                        get: { store.settings.reasoningEffort },
                        set: { store.settings.reasoningEffort = $0; store.persist() }
                    )) {
                        ForEach(ReasoningEffort.allCases) { effort in
                            Text(effort.menuTitle).tag(effort)
                        }
                    }
                    Divider()
                    Toggle(isOn: Binding(
                        get: { store.settings.tokenSaverMode },
                        set: { store.settings.tokenSaverMode = $0; store.persist() }
                    )) {
                        Label("省 Token 模式", systemImage: "leaf")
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
                    .padding(.horizontal, 9)
                    .frame(height: 30, alignment: .center)
                    .foregroundStyle(isCustom ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                    .background(isCustom ? accent.opacity(0.14) : ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("思考程度")

                Button {
                    vm.showModelPicker = true
                } label: {
                    HStack(spacing: 3) {
                        Text(store.activeProviderAndModel?.model.label ?? "选择模型")
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 30, alignment: .center)
                    .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                    .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("选择模型")
                .layoutPriority(1)

                if vm.isGenerating {
                    Button {
                        vm.stopGeneration()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32, alignment: .center)
                            .background(accent, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("暂停生成")
                } else {
                    Button {
                        let text = vm.promptText
                        vm.promptText = ""
                        isPromptFocused.wrappedValue = false
                        vm.startPromptTask(text)
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32, alignment: .center)
                            .background(accent, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("发送")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .scritaControlCapsule(interactive: true)

            if !vm.promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && store.settings.tokenSaverMode {
                HStack(spacing: 4) {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.green)
                    Text("预估输入 ~\(vm.estimatedPromptTokens) tok · 省 Token")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
            }
        }
    }
}
