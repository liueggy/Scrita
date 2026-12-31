import SwiftUI
import PhotosUI
import UIKit
import ScritaCore

struct StudioChatPane: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var vm: StudioViewModel
    let accent: Color
    var isPromptFocused: Binding<Bool>

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var followLatest = true
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var voice = VoiceComposer()
    @AppStorage(VoiceAssets.enabledKey) private var holdEnabled = true

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        VStack(spacing: 0) {
            chatScrollView
            composerBar
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
                .padding(.top, 6)
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhotoItem, matching: .images)
        #if DEBUG && targetEnvironment(simulator)
        .modifier(ChatSimulatorFixture(vm: vm, voice: voice))
        #endif
        .onChange(of: selectedPhotoItem) { _, newItem in
            Task {
                if let data = try? await newItem?.loadTransferable(type: Data.self) {
                    vm.attachImageData(data)
                }
            }
        }
    }

    // MARK: - Transcript Scroll

    private var chatScrollView: some View {
        let messages = vm.project?.messages ?? []
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    if messages.isEmpty && vm.localCard == nil {
                        emptyState
                    } else {
                        ForEach(messages) { msg in
                            messageRow(msg, isLastMessage: msg.id == messages.last?.id)
                                .id(msg.id)
                        }
                    }

                    if let card = vm.localCard {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Label(card == .lockLayout ? "锁屏布局向导" : "选择改进方向",
                                      systemImage: card == .lockLayout ? "lock.fill" : "checklist")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(accent)
                                    .accessibilityAddTraits(.isHeader)
                                Text(card == .lockLayout ? "本机预览" : "仅填入草稿")
                                    .font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    toggleCard(card)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                        .frame(width: 44, height: 44)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("关闭向导")
                                .accessibilityIdentifier("assistant.closeCard")
                            }
                            if card == .lockLayout {
                                AssistantLayoutGuide(vm: vm, accent: accent) {
                                    isPromptFocused.wrappedValue = true
                                }
                            } else {
                                AssistantChoiceView(vm: vm, card: card, accent: accent) {
                                    isPromptFocused.wrappedValue = true
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 14)
                        .scritaCardSurface(cornerRadius: 18)
                        .id(card.title)
                        .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.98)))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            .accessibilityIdentifier("assistant.transcript")
            .scrollDismissesKeyboard(.interactively)
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { value in
                if vm.isGenerating && abs(value.translation.height) > abs(value.translation.width) {
                    followLatest = false
                }
            })
            .overlay(alignment: .bottomTrailing) {
                if vm.isGenerating && !followLatest {
                    Button {
                        followLatest = true
                        if let id = messages.last?.id { proxy.scrollTo(id, anchor: .bottom) }
                    } label: {
                        Image(systemName: "arrow.down")
                            .font(.caption.weight(.bold))
                            .scritaIconCircle(size: 36, active: true, accent: accent)
                    }
                    .buttonStyle(.scritaPressable)
                    .accessibilityLabel("跟随回复")
                    .padding(12)
                }
            }
            .onChange(of: messages.count) { _, _ in
                followLatest = true
                if let id = messages.last?.id {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { proxy.scrollTo(id, anchor: .bottom) }
                }
            }
            .onChange(of: vm.isStageCollapsed) { _, collapsed in
                if !collapsed, let card = vm.localCard { proxy.scrollTo(card.title, anchor: .top) }
            }
            .onChange(of: vm.localCard) { _, card in
                if let card { proxy.scrollTo(card.title, anchor: .top) }
            }
            .onAppear {
                if let card = vm.localCard { proxy.scrollTo(card.title, anchor: .top) }
                else if let last = messages.last { proxy.scrollTo(last.id, anchor: last.card == nil ? .bottom : .top) }
            }
            .onChange(of: (vm.liveStreamSnapshot?.contentText.count ?? 0) / 70) { _, _ in
                if vm.isGenerating && followLatest, let id = messages.last?.id { proxy.scrollTo(id, anchor: .bottom) }
            }
            .onChange(of: vm.isGenerating) { _, generating in
                if !generating && followLatest, let msg = messages.last {
                    proxy.scrollTo(msg.id, anchor: msg.card == nil ? .bottom : .top)
                }
            }
        }
    }

    // MARK: - Local starting points

    private func toggleCard(_ card: AssistantCard) {
        ScritaHaptics.selection(enabled: store.settings.enableHaptics)
        isPromptFocused.wrappedValue = false
        withAnimation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.08)) {
            vm.toggleCard(card)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("快速开始").font(.headline)
                Spacer()
                Text("无需模型").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 5)
            VStack(spacing: 0) {
                startAction("选择改进方向", symbol: "checklist", hint: "填入草稿", id: "direction") {
                    toggleCard(.direction)
                }
                Divider().padding(.leading, 56)
                startAction("锁屏布局向导", symbol: "lock", hint: "试用布局", id: "lock") {
                    toggleCard(.lockLayout)
                }
                Divider().padding(.leading, 56)
                startAction("对比组件尺寸", symbol: "square.grid.2x2", hint: "离线预览", id: "matrix") {
                    isPromptFocused.wrappedValue = false
                    vm.showMatrixSheet = true
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
        }
        .padding(.vertical, 12)
        .disabled(voice.busy)
    }

    private func startAction(_ title: String, symbol: String, hint: String, id: String,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ScritaIconBadge(symbol: symbol, tint: accent, size: 30)
                Text(title).font(.subheadline.weight(.medium)).layoutPriority(1)
                Spacer(minLength: 0)
                ViewThatFits(in: .horizontal) {
                    Text(hint).font(.caption).foregroundStyle(.secondary).fixedSize()
                    Color.clear.frame(width: 0, height: 0)
                }
                Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.scritaPressable(scale: 0.987))
        .accessibilityLabel(title)
        .accessibilityIdentifier("assistant.start." + id)
    }

    @ViewBuilder
    private func messageRow(_ msg: ChatMessage, isLastMessage: Bool) -> some View {
        if msg.role == .user {
            HStack(alignment: .bottom, spacing: 6) {
                Spacer(minLength: 28)
                Button {
                    vm.beginEditing(msg)
                    isPromptFocused.wrappedValue = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.caption)
                        .scritaIconCircle(size: 28, active: vm.editingMessageId == msg.id, accent: accent)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.scritaPressable)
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
                    ChatMarkdownView(source: msg.text, accent: ScritaTheme.inkOnPrimary(isDark: isDark), tone: .prompt)
                        .equatable()
                        .foregroundStyle(ScritaTheme.inkOnPrimary(isDark: isDark))
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .background(
                            vm.editingMessageId == msg.id
                                ? ScritaTheme.inkPrimary(isDark: isDark).opacity(0.75)
                                : ScritaTheme.inkPrimary(isDark: isDark),
                            in: UnevenRoundedRectangle(
                                topLeadingRadius: 18,
                                bottomLeadingRadius: 18,
                                bottomTrailingRadius: 5,
                                topTrailingRadius: 18,
                                style: .continuous
                            )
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
                Spacer(minLength: 20)
            }
        } else {
            assistantBubble(msg, isLastMessage: isLastMessage)
        }
    }

    private func assistantBubble(_ msg: ChatMessage, isLastMessage: Bool) -> some View {
        let isErrorBubble = msg.text.hasPrefix("请求失败") || msg.text.hasPrefix("当前服务商") || msg.text.hasPrefix("尚未选择可用模型")
        let isReasoningExpanded = vm.expandedReasoningIds.contains(msg.id)
        return HStack {
            VStack(alignment: .leading, spacing: 9) {
                if let reasoning = msg.reasoningText, !reasoning.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Button {
                            withAnimation(reduceMotion ? nil : .spring(duration: 0.24, bounce: 0.08)) {
                                if isReasoningExpanded {
                                    vm.expandedReasoningIds.remove(msg.id)
                                } else {
                                    vm.expandedReasoningIds.insert(msg.id)
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "brain")
                                    .font(.caption)
                                    .foregroundStyle(accent)
                                Text(msg.reasoningDurationSeconds.map { "已思考 \($0)s" } ?? "思考过程")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                                Text("· \(reasoning.count) 字")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(ScritaTheme.inkTertiary(isDark: isDark))
                                Spacer()
                                Image(systemName: isReasoningExpanded ? "chevron.up" : "chevron.down")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(ScritaTheme.inkTertiary(isDark: isDark))
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 30)
                            .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        if isReasoningExpanded {
                            ScrollView {
                                ChatMarkdownView(source: reasoning, accent: accent, tone: .reasoning)
                                    .equatable()
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(9)
                            }
                            .frame(maxHeight: 160)
                            .background(ScritaTheme.elevatedCanvas(isDark: isDark).opacity(0.8), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }

                if let labels = msg.toolLabels, !labels.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: "wrench.and.screwdriver")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(accent)
                        Text(labels.joined(separator: " · "))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: Capsule())
                    .accessibilityLabel("已使用 " + labels.joined(separator: "、"))
                }

                if msg.text != msg.card?.title {
                    ChatMarkdownView(source: msg.text, accent: accent)
                        .equatable()
                        .foregroundStyle(isErrorBubble ? ScritaTheme.signalRed(isDark: isDark) : ScritaTheme.inkPrimary(isDark: isDark))
                        .textSelection(.enabled)
                }

                if let embeds = msg.embeds, !embeds.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(embeds) { embed in
                            AssistantEmbedCard(embed: embed, accent: accent)
                        }
                    }
                }

                if let card = msg.card {
                    if isLastMessage {
                        AssistantChoiceView(vm: vm, card: card, accent: accent) {
                            isPromptFocused.wrappedValue = true
                        }
                    } else {
                        ChatOptionLabel(source: card.title, font: .subheadline.weight(.medium), accent: accent).equatable()
                        if !card.choices.isEmpty {
                            ChatOptionLabel(source: card.choices.joined(separator: " · "), font: .caption, accent: accent)
                                .equatable().foregroundStyle(.secondary)
                        }
                    }
                }

                if isErrorBubble {
                    HStack(spacing: 8) {
                        Button {
                            vm.showLogsSheet = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.text.magnifyingglass")
                                Text("日志")
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                            .padding(.horizontal, 11)
                            .frame(height: 28)
                            .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: Capsule())
                        }
                        .buttonStyle(.scritaPressable)

                        if msg.text.contains("服务商") || msg.text.contains("可用模型") || msg.text.contains("ChatGPT") {
                            Button {
                                vm.showModelPicker = true
                            } label: {
                                Text("管理模型")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 11)
                                    .frame(height: 28)
                                    .background(accent, in: Capsule())
                            }
                            .buttonStyle(.scritaPressable)
                        }
                    }
                }

                // Code Change Receipt Card
                if msg.snapshotVersion != nil || msg.tokenSummary != nil {
                    HStack(spacing: 8) {
                        if let ver = msg.snapshotVersion {
                            Text("v\(ver)")
                                .font(.caption2.monospaced().weight(.bold))
                                .foregroundStyle(accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(accent.opacity(0.12), in: Capsule())
                        }
                        if let diff = msg.diffSummary {
                            Text(diff)
                                .font(.caption2.monospaced().weight(.medium))
                                .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                        }
                        if let tok = msg.tokenSummary {
                            Text(tok)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(ScritaTheme.inkTertiary(isDark: isDark))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if msg.snapshotVersion != nil {
                            Button {
                                vm.workspaceTab = .code
                            } label: {
                                Text("代码")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(accent)
                            }
                            .buttonStyle(.plain)

                            Button {
                                vm.showHistorySheet = true
                            } label: {
                                Text("对比")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.6)
                    )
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
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            vm.regenerateLastPrompt()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                Text("重试")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 2)
                }
            }
            .padding(13)
            .scritaCardSurface(cornerRadius: 18)
            Spacer(minLength: 20)
        }
    }

    private func streamingAssistantBubble() -> some View {
        let snap = vm.liveStreamSnapshot
        let reply = AssistantReply(snap?.contentText ?? "")
        let summary = reply.stream
        let reasoning = snap?.reasoningText ?? ""
        let phase: String = {
            if let tool = snap?.toolLabel { return tool }
            if reply.hasCardFence { return "整理选项" }
            if let lines = summary.codeLineCount { return "编写组件 · \(lines) 行" }
            if !reply.body.isEmpty { return "正在回复" }
            if !reasoning.isEmpty { return "正在思考" }
            return "正在连接模型"
        }()
        return VStack(alignment: .leading, spacing: 9) {
            AssistantActivity(label: phase, accent: accent)
            if !reasoning.isEmpty {
                DisclosureGroup("思考 · \(snap?.reasoningSeconds ?? 0)s · \(reasoning.count) 字",
                                isExpanded: $vm.isLiveReasoningExpanded) {
                    ScrollView {
                        ChatMarkdownView(source: reasoning, accent: accent, tone: .reasoning, streaming: true)
                            .equatable()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 132)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            if !summary.proseText.isEmpty {
                StreamingProse(text: summary.proseText, accent: accent)
            }
            if let lines = summary.codeLineCount {
                HStack(spacing: 6) {
                    Image(systemName: "curlybraces")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(accent)
                    Text("正在生成脚本代码 · 已写入 \(lines) 行")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            if let card = reply.card {
                AssistantChoiceView(vm: vm, card: card, accent: accent) {}
                    .allowsHitTesting(false)
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .padding(13)
        .scritaCardSurface(cornerRadius: 18)
    }

    // MARK: - Calm Native Composer Surface

    private var composerBar: some View {
        let isEmptyPrompt = vm.promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let focused = isPromptFocused.wrappedValue

        return VStack(spacing: 6) {
            if store.chatGPT.usingPlan {
                HStack {
                    Text(store.chatGPT.limited ? "ChatGPT · 已达限制" : "使用 ChatGPT 套餐")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Link("管理用量", destination: ChatGPTAuthorization.usage)
                }
                .font(.caption.weight(.medium))
                .padding(.horizontal, 8)
            }

            VStack(alignment: .leading, spacing: 2) {
                if vm.editingMessageId != nil {
                    HStack(spacing: 6) {
                        Image(systemName: "pencil")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(accent)
                        Text("正在修改已发指令")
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
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(accent.opacity(0.10), in: Capsule())
                }

                if let data = vm.attachedImageData, let ui = UIImage(data: data) {
                    HStack(spacing: 8) {
                        Image(uiImage: ui)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 28, height: 28)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        Text("已附加参考图（自动压缩）")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button { vm.attachedImageData = nil } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 6)
                }

                VoiceInputRow(voice: voice, vm: vm, focus: isPromptFocused, accent: accent)

                composerActions(empty: isEmptyPrompt)
                    .disabled(voice.busy)
                    .accessibilityHidden(voice.busy)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(ScritaTheme.cardBackground(isDark: isDark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        focused ? accent.opacity(0.75) : ScritaTheme.border(isDark: isDark),
                        lineWidth: focused ? 1.25 : 0.75
                    )
            )
            .shadow(color: .black.opacity(isDark ? 0.25 : 0.04), radius: 8, y: 2)
            .overlay(alignment: .bottom) {
                if voice.busy {
                    VoiceRecordingPanel(voice: voice, accent: accent)
                        .transition(reduceMotion ? .identity : .opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: voice.busy)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: focused)
        }
    }

    private func composerActions(empty: Bool) -> some View {
        HStack(spacing: 4) {
            Menu {
                Button("附加参考图", systemImage: "photo") { showPhotoPicker = true }
                Section("本机操作") {
                    Button("锁屏布局向导", systemImage: "lock") { toggleCard(.lockLayout) }
                    Button("方向选择卡片", systemImage: "list.bullet.circle") { toggleCard(.direction) }
                    Button("对比组件尺寸", systemImage: "square.grid.2x2") { vm.showMatrixSheet = true }
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 34, height: 34)
                    .background(Color(.tertiarySystemFill), in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("添加参考图或本机操作")
            .accessibilityIdentifier("assistant.menu")
            .disabled(vm.isGenerating)

            Button {
                isPromptFocused.wrappedValue = false
                vm.showModelPicker = true
            } label: {
                HStack(spacing: 5) {
                    Text(store.activeProviderAndModel?.model.label ?? "选择模型")
                        .font(.footnote.weight(.medium)).lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(Color(.tertiarySystemFill), in: Capsule())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.scritaPressable)
            .accessibilityLabel("选择模型")
            .accessibilityValue(store.activeProviderAndModel?.model.label ?? "未选择")
            .accessibilityIdentifier("assistant.models")
            .disabled(vm.isGenerating)

            Button {
                isPromptFocused.wrappedValue = false
                vm.showAITools = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: vm.useFunctionCalling ? "checkmark.circle.fill" : "sparkles")
                        .foregroundStyle(accent)
                    Text("AI 工具")
                        .foregroundStyle(vm.useFunctionCalling ? accent : Color.primary)
                }
                .font(.footnote.weight(.medium))
                .padding(.horizontal, 6)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .fixedSize()
            .buttonStyle(.scritaPressable)
            .accessibilityLabel("AI 工具与知识库")
            .accessibilityValue(vm.useFunctionCalling ? "本次会话允许模型调用工具" : "本次会话未启用模型调用")
            .accessibilityIdentifier("assistant.tools")

            Spacer(minLength: 0)
            if holdEnabled {
                Button {
                    if voice.holdPad {
                        voice.holdPad = false
                        isPromptFocused.wrappedValue = true
                    } else {
                        isPromptFocused.wrappedValue = false
                        if voice.canDictate { voice.holdPad = true }
                        else { voice.setupPresented = true }
                    }
                } label: {
                    Image(systemName: voice.holdPad ? "keyboard" : "waveform")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(voice.holdPad ? accent : Color.primary)
                        .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.scritaPressable)
                .accessibilityLabel(voice.holdPad ? "切换到键盘" : (voice.canDictate ? "切换到按住说话" : "语音输入设置与手势练习"))
                .accessibilityIdentifier(voice.holdPad ? "assistant.keyboard" : (voice.canDictate ? "assistant.voiceMode" : "assistant.voiceSettings"))
            }

            Button {
                if vm.isGenerating { vm.stopGeneration() }
                else {
                    isPromptFocused.wrappedValue = false
                    vm.submitDraft()
                }
            } label: {
                Image(systemName: vm.isGenerating ? "stop.fill" : "arrow.up")
                    .font(.system(size: vm.isGenerating ? 12 : 16, weight: .bold))
                    .foregroundStyle(empty && !vm.isGenerating ? Color.secondary : .white)
                    .frame(width: 36, height: 36)
                    .background(empty && !vm.isGenerating ? Color(.tertiarySystemFill) : accent, in: Circle())
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.scritaPressable)
            .disabled(empty && !vm.isGenerating)
            .accessibilityLabel(vm.isGenerating ? "暂停生成" : "发送")
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}
