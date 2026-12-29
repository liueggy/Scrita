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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var followLatest = true
    @State private var selectedPhotoItem: PhotosPickerItem?

    private var isDark: Bool { colorScheme == .dark }

    private let starters: [(icon: String, title: String, subtitle: String, prompt: String)] = [
        ("circle.grid.3x3.fill", "点阵仪表", "延迟点阵与节点切换", "改造成 Nothing 点阵风系统监控，展示延迟与 CPU/内存点阵条，支持点击切换节点。"),
        ("checkmark.circle", "每日打卡", "原生 +1 状态持久化", "改造成支持 iOS 17 原生按钮 +1 打卡的每日习惯卡片，并持久化状态。"),
        ("calendar", "今日日程", "日历与待办双源聚合", "读取 CalendarEvent.today() 与 Reminder.allIncomplete() 展示接下来的日程和待办。"),
        ("timer", "极简倒数", "等宽大数字与进度条", "做一个暖纸风极简倒数日，大号等宽数字显示剩余天数与点阵进度条。")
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
            if !isPromptFocused.wrappedValue && !vm.isGenerating {
                quickActionChips
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
                    .padding(.bottom, 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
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

    // MARK: - Transcript Scroll

    private var chatScrollView: some View {
        let messages = vm.project?.messages ?? []
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    if messages.isEmpty {
                        emptyStudioBlueprints
                    } else {
                        ForEach(messages) { msg in
                            messageRow(msg, isLastMessage: msg.id == messages.last?.id)
                                .id(msg.id)
                        }
                    }

                    if let card = vm.localCard {
                        Group {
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
                        .padding(14)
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

    // MARK: - Editorial Empty State & Zero-Token Theme Switcher

    private var emptyStudioBlueprints: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Instant 0-Token Theme Switcher Strip
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("即刻换肤")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                    Spacer()
                    Text("0 TOKEN")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(accent.opacity(0.11), in: Capsule())
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ThemePreset.all) { preset in
                            Button {
                                vm.applyThemePreset(preset)
                            } label: {
                                HStack(spacing: 6) {
                                    ZStack {
                                        Circle()
                                            .fill(Color(hex: preset.background))
                                            .frame(width: 16, height: 16)
                                        Circle()
                                            .fill(Color(hex: preset.accent))
                                            .frame(width: 6, height: 6)
                                    }
                                    .overlay(Circle().strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75))
                                    Text(preset.name)
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                }
                                .padding(.horizontal, 10)
                                .frame(height: 30)
                                .scritaCardSurface(cornerRadius: 15, elevated: false)
                            }
                            .buttonStyle(.scritaPressable)
                        }
                    }
                }
            }

            // 2×2 AI Blueprint Cards
            HStack {
                Text("AI 改造蓝图")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                Spacer()
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(starters, id: \.title) { item in
                    Button {
                        vm.startPromptTask(item.prompt)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                ScritaIconBadge(symbol: item.icon, tint: accent, size: 28)
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(ScritaTheme.inkTertiary(isDark: isDark))
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                    .lineLimit(1)
                                Text(item.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(11)
                        .scritaCardSurface(cornerRadius: 16)
                    }
                    .buttonStyle(.scritaPressable)
                    .disabled(vm.isGenerating)
                }
            }
        }
        .padding(.top, 2)
    }

    // MARK: - Message Bubbles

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
                    Text(msg.text)
                        .font(.subheadline)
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
                                Text(reasoning)
                                    .font(.caption)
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
                    markdownText(msg.text)
                        .font(.subheadline)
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
                        Text(verbatim: card.title).font(.subheadline.weight(.medium))
                        if !card.choices.isEmpty {
                            Text(verbatim: card.choices.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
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
                                onOpenSettings()
                            } label: {
                                Text("前往设置")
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
            .padding(13)
            .scritaCardSurface(cornerRadius: 18)
            Spacer(minLength: 20)
        }
    }

    private func markdownText(_ raw: String) -> Text {
        if let attr = try? AttributedString(markdown: raw, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            return Text(attr)
        }
        return Text(raw)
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
                        Text(verbatim: reasoning)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 132)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            if !summary.proseText.isEmpty {
                StreamingProse(text: summary.proseText)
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

    // MARK: - Quick Decision Chips

    private var quickActionChips: some View {
        HStack(spacing: 6) {
            Button { vm.toggleCard(.direction) } label: {
                choiceChip("选方向", symbol: "list.bullet.circle", active: vm.localCard == .direction)
            }
            .buttonStyle(.scritaPressable)
            .accessibilityIdentifier("assistant.direction")

            Button { vm.toggleCard(.lockLayout) } label: {
                choiceChip("锁屏布局", symbol: "lock", active: vm.localCard == .lockLayout)
            }
            .buttonStyle(.scritaPressable)
            .accessibilityIdentifier("assistant.lockLayout")

            Button { vm.showAITools = true } label: {
                choiceChip("AI 工具", symbol: "wrench.and.screwdriver")
            }
            .buttonStyle(.scritaPressable)
            .accessibilityIdentifier("assistant.tools")

            Menu {
                Button("精简排版", systemImage: "text.alignleft") {
                    vm.appendDraft("请精简排版，保留最重要的信息，检查每种尺寸是否溢出。")
                    isPromptFocused.wrappedValue = true
                }
                Menu("换配色 · 0 Token", systemImage: "paintpalette") {
                    ForEach(ThemePreset.all) { preset in
                        Button(preset.name) { vm.applyThemePreset(preset) }
                    }
                }
                Section("按需注入参考") {
                    ForEach(lazyHints, id: \.title) { item in
                        Button(item.title) {
                            vm.appendDraft(item.hint)
                            isPromptFocused.wrappedValue = true
                        }
                    }
                }
            } label: {
                Image(systemName: "plus")
                    .font(.caption.weight(.bold))
                    .scritaIconCircle(size: 32, active: false, accent: accent)
            }
            .buttonStyle(.scritaPressable)
            .accessibilityLabel("配色与参考")
        }
        .disabled(vm.isGenerating)
    }

    private func choiceChip(_ title: String, symbol: String, active: Bool = false) -> some View {
        ViewThatFits(in: .horizontal) {
            Label(title, systemImage: symbol).fixedSize()
            Text(title).lineLimit(1).minimumScaleFactor(0.8)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 32)
        .foregroundStyle(active ? ScritaTheme.inkOnPrimary(isDark: isDark) : ScritaTheme.inkPrimary(isDark: isDark))
        .background(active ? ScritaTheme.inkPrimary(isDark: isDark) : ScritaTheme.cardBackground(isDark: isDark), in: Capsule())
        .overlay(Capsule().strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: active ? 0 : 0.75))
        .contentShape(Capsule())
    }

    // MARK: - Two-Deck Commercial Composer Surface

    private var composerBar: some View {
        let hasAttachment = vm.attachedImageData != nil
        let isEmptyPrompt = vm.promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let focused = isPromptFocused.wrappedValue
        let activeModel = store.activeProviderAndModel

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

            VStack(alignment: .leading, spacing: 6) {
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

                // Deck 1: Spacious full-width prompt input
                TextField(
                    vm.editingMessageId != nil ? "修改指令后重新发送…" : "描述想要的组件、交互或视觉细节…",
                    text: $vm.promptText,
                    axis: .vertical
                )
                .font(.subheadline)
                .lineLimit(1...5)
                .focused(isPromptFocused)
                .accessibilityIdentifier("assistant.composer")
                .padding(.horizontal, 6)
                .padding(.top, 2)
                .frame(minHeight: 28, alignment: .leading)

                // Deck 2: Precision Accessory & Action Toolbar
                HStack(spacing: 6) {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Image(systemName: hasAttachment ? "photo.fill" : "photo")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(hasAttachment ? accent : ScritaTheme.inkSecondary(isDark: isDark))
                            .frame(width: 30, height: 30)
                            .background(
                                hasAttachment ? accent.opacity(0.14) : ScritaTheme.elevatedCanvas(isDark: isDark),
                                in: Circle()
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("附加参考图")

                    Button {
                        vm.showModelPicker = true
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(activeModel != nil ? ScritaTheme.signalGreen(isDark: isDark) : ScritaTheme.inkTertiary(isDark: isDark))
                                .frame(width: 5.5, height: 5.5)
                            Text(activeModel?.model.label ?? "选择模型")
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                                .opacity(0.65)
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 28)
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                        .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: Capsule())
                    }
                    .buttonStyle(.scritaPressable)
                    .accessibilityLabel("选择模型")
                    .frame(maxWidth: 150, alignment: .leading)
                    .disabled(vm.isGenerating)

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
                                .font(.system(size: 11, weight: .medium))
                            if let badge = activeEffort.shortBadge {
                                Text(badge)
                                    .font(.caption2.weight(.semibold))
                            }
                            if !isEmptyPrompt && store.settings.tokenSaverMode {
                                Text("· ~\(vm.estimatedPromptTokens)t")
                                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                                    .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                            }
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 28)
                        .foregroundStyle(isCustom ? accent : ScritaTheme.inkSecondary(isDark: isDark))
                        .background(isCustom ? accent.opacity(0.14) : ScritaTheme.elevatedCanvas(isDark: isDark), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("思考程度")

                    Spacer(minLength: 4)

                    if vm.isGenerating {
                        Button {
                            vm.stopGeneration()
                        } label: {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 32, height: 32)
                                .background(accent, in: Circle())
                        }
                        .buttonStyle(.scritaPressable)
                        .accessibilityLabel("暂停生成")
                    } else {
                        Button {
                            let text = vm.promptText
                            vm.promptText = ""
                            isPromptFocused.wrappedValue = false
                            vm.startPromptTask(text)
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(isEmptyPrompt ? ScritaTheme.inkTertiary(isDark: isDark) : .white)
                                .frame(width: 32, height: 32)
                                .background(
                                    isEmptyPrompt ? ScritaTheme.elevatedCanvas(isDark: isDark) : accent,
                                    in: Circle()
                                )
                        }
                        .buttonStyle(.scritaPressable)
                        .disabled(isEmptyPrompt)
                        .accessibilityLabel("发送")
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(ScritaTheme.cardBackground(isDark: isDark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        focused ? accent.opacity(0.75) : ScritaTheme.border(isDark: isDark),
                        lineWidth: focused ? 1.25 : 0.75
                    )
            )
            .shadow(color: .black.opacity(isDark ? 0.25 : 0.04), radius: 8, y: 2)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: focused)
        }
    }
}
