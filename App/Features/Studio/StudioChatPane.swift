import SwiftUI
import PhotosUI
import UIKit
import ScritaCore

struct StudioChatPane: View {
    @Environment(ScritaStore.self) private var store
    @Bindable var vm: StudioViewModel
    let accent: Color
    var isPromptFocused: FocusState<Bool>.Binding
    var onOpenSettings: () -> Void

    @State private var selectedPhotoItem: PhotosPickerItem?

    private let starters: [(icon: String, title: String, prompt: String)] = [
        ("sparkles", "极光天气卡片", "将此组件改造成极光渐变天气卡片，支持点击切换今日与未来趋势视图，并适配锁屏。"),
        ("checkmark.circle", "今日习惯打卡", "将此组件改成带进度环的每日习惯打卡卡片，点击按钮可累加今日完成次数并持久化。"),
        ("cpu", "系统状态仪表", "设计一个深色玻璃感仪表盘组件，展示 CPU、内存与网络延迟三个指标，支持点击刷新。"),
        ("calendar", "流光倒数日", "做一个带三色渐变背景的倒数日组件，醒目显示剩余天数与百分比进度条，支持切换事件。")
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
                                .foregroundStyle(.primary)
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
                        .foregroundStyle(vm.editingMessageId == msg.id ? accent : .secondary)
                        .frame(width: 28, height: 28)
                        .background(Color(.tertiarySystemFill), in: Circle())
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
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            vm.editingMessageId == msg.id ? accent.opacity(0.75) : accent,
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

                markdownText(msg.text)
                    .font(.subheadline)
                    .foregroundStyle(isErrorBubble ? Color.red : Color.primary)
                    .textSelection(.enabled)

                if isErrorBubble {
                    HStack(spacing: 10) {
                        Button {
                            vm.showLogsSheet = true
                        } label: {
                            Label("查看日志", systemImage: "doc.text.magnifyingglass")
                                .font(.caption.weight(.medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        if msg.text.contains("服务商") || msg.text.contains("可用模型") {
                            Button("前往设置") { onOpenSettings() }
                                .font(.caption.weight(.medium))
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
                        Button("代码") { vm.workspaceTab = .code }
                            .font(.caption.weight(.medium))
                        Button("对比") { vm.showHistorySheet = true }
                            .font(.caption.weight(.medium))
                    }
                    .padding(8)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                if isLastMessage && !vm.isGenerating {
                    HStack(spacing: 12) {
                        Button {
                            UIPasteboard.general.string = msg.text
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)

                        Button {
                            vm.regenerateLastPrompt()
                        } label: {
                            Label("重试", systemImage: "arrow.clockwise")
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
                        Image(systemName: vm.isLiveReasoningExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                    markdownText(summary.proseText)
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

    private var quickActionChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(GradientPreset.all.prefix(8)) { preset in
                        Button(preset.name) {
                            vm.applyGradientPreset(preset)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "paintpalette")
                            .font(.caption2)
                        Text("换渐变")
                    }
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .scritaControlCapsule(interactive: true)
                }
                .disabled(vm.isGenerating)

                ForEach(["点击切换视图", "锁屏布局", "优化排版"], id: \.self) { chip in
                    Button(chip) {
                        vm.startPromptTask(chip)
                    }
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .scritaControlCapsule(interactive: true)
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
                    .accessibilityLabel("取消编辑")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(accent.opacity(0.1), in: Capsule())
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
                }
                .padding(.horizontal, 12)
            }

            let hasAttachment = vm.attachedImageData != nil
            HStack(alignment: .bottom, spacing: 6) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Image(systemName: "photo")
                        .frame(width: 30, height: 30)
                        .foregroundStyle(hasAttachment ? accent : .secondary)
                }

                TextField(vm.editingMessageId != nil ? "修改指令后重发…" : "描述需求…", text: $vm.promptText, axis: .vertical)
                    .font(.subheadline)
                    .lineLimit(1...4)
                    .focused(isPromptFocused)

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
                    .padding(.vertical, 6)
                    .foregroundStyle(isCustom ? accent : .secondary)
                    .background(isCustom ? accent.opacity(0.14) : Color(.tertiarySystemFill), in: Capsule())
                }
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
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .foregroundStyle(.primary)
                    .background(Color(.tertiarySystemFill), in: Capsule())
                }
                .accessibilityLabel("选择模型")
                .layoutPriority(1)

                if vm.isGenerating {
                    Button {
                        vm.stopGeneration()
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
                        let text = vm.promptText
                        vm.promptText = ""
                        isPromptFocused.wrappedValue = false
                        vm.startPromptTask(text)
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(accent, in: Circle())
                    }
                    .disabled(vm.promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("发送")
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .scritaControlCapsule(interactive: true)
        }
    }
}
