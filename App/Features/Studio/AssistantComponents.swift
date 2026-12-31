import SwiftUI
import UIKit
import ScritaCore

struct AssistantActivity: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let label: String
    let accent: Color

    var body: some View {
        HStack(spacing: 10) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                HStack(spacing: 3) {
                    ForEach(0..<4, id: \.self) { i in
                        let phase = reduceMotion ? 0.65 : (1 + sin(t * 4.8 - Double(i) * 0.85)) / 2
                        Capsule()
                            .fill(accent.opacity(0.38 + phase * 0.62))
                            .frame(width: 3, height: 5 + 10 * phase)
                    }
                }
                .frame(width: 22, height: 18)
            }
            .accessibilityHidden(true)
            Text(label)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .contentTransition(reduceMotion ? .identity : .numericText())
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: label)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Smooth short SSE bursts without delaying the final reply or animating the
/// entire transcript on every frame.
struct StreamingProse: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: String
    let accent: Color
    @State private var displayed = ""

    var body: some View {
        ChatMarkdownView(source: reduceMotion ? text : displayed, accent: accent, streaming: true)
            .equatable()
            .frame(maxWidth: .infinity, alignment: .leading)
            .task(id: text) {
                guard !reduceMotion else { displayed = text; return }
                // When the provider rewrites a prefix (or a control block
                // closes), never replay the whole message from its first line.
                guard text.hasPrefix(displayed), text.utf8.count < 8_192 else { displayed = text; return }
                var tail = text.dropFirst(displayed.count)
                while !tail.isEmpty && !Task.isCancelled {
                    let count = max(1, (tail.count + 2) / 3)
                    displayed.append(contentsOf: tail.prefix(count))
                    tail = tail.dropFirst(count)
                    if !tail.isEmpty { try? await Task.sleep(for: .milliseconds(24)) }
                }
            }
    }
}

private struct AssistantOptions: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let card: AssistantCard
    let accent: Color
    @Binding var selected: Set<String>

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ChatOptionLabel(source: card.title, font: .subheadline.weight(.semibold), accent: accent)
                    .equatable()
                    .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                Spacer(minLength: 4)
                if !card.choices.isEmpty {
                    Text(card.multiple ? "可多选" : "单选")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                }
            }
            ForEach(card.choices, id: \.self) { choice in
                let active = selected.contains(choice)
                Button {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.22, bounce: 0.12)) {
                        if active { _ = selected.remove(choice) }
                        else if card.multiple { _ = selected.insert(choice) }
                        else { selected = [choice] }
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: active ? "checkmark.circle.fill" : "circle")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(active ? accent : ScritaTheme.inkTertiary(isDark: isDark))
                        ChatOptionLabel(source: choice, font: .subheadline.weight(active ? .medium : .regular), accent: accent)
                            .equatable()
                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .frame(minHeight: 44)
                    .background(
                        active ? accent.opacity(isDark ? 0.16 : 0.09) : ScritaTheme.elevatedCanvas(isDark: isDark),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(active ? accent.opacity(0.45) : ScritaTheme.border(isDark: isDark), lineWidth: 0.75)
                    )
                }
                .buttonStyle(.scritaPressable(scale: 0.985))
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier("assistant.choice." + choice)
            }
        }
    }
}

/// A local, user-driven flow for trying a full card interaction before a
/// provider is configured. Only these two built-in cards may change switches.
struct AssistantLayoutGuide: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var vm: StudioViewModel
    let accent: Color
    let onDraft: () -> Void
    private enum Step { case layout, preferences, done }
    @State private var step = Step.layout
    @State private var layout = Set<String>()
    @State private var selected = Set<String>()
    @State private var hasPreferences = false

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if vm.isRunning {
                AssistantActivity(label: "正在预览" + vm.family.displayName, accent: accent)
            }

            switch step {
            case .layout:
                AssistantOptions(card: .lockLayout, accent: accent, selected: $layout)
                Button {
                    guard let index = AssistantCard.lockLayout.choices.firstIndex(where: layout.contains) else { return }
                    vm.perform(AssistantCard.lockLayout.actions[index])
                    if !hasPreferences {
                        let values = [!ScriptableStageView.isLightBackdrop(vm.wallpaper),
                                      vm.preview.actionsEnabled, vm.preview.dialogsEnabled]
                        selected = Set(zip(AssistantCard.previewSettings.choices, values).compactMap { $0.1 ? $0.0 : nil })
                        hasPreferences = true
                    }
                    step = .preferences
                } label: {
                    HStack(spacing: 6) {
                        Text("预览选择")
                        Image(systemName: "arrow.right")
                            .font(.caption.weight(.bold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(layout.isEmpty || vm.isRunning ? accent.opacity(0.4) : accent, in: Capsule())
                }
                .buttonStyle(.scritaPressable)
                .disabled(layout.isEmpty || vm.isRunning)
                .accessibilityIdentifier("assistant.previewSelection")

            case .preferences:
                AssistantOptions(card: .previewSettings, accent: accent, selected: $selected)
                HStack(spacing: 10) {
                    Button {
                        step = .layout
                        vm.isStageCollapsed = true
                    } label: {
                        Label("上一步", systemImage: "chevron.left")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                    }
                    .buttonStyle(.scritaPressable)
                    .disabled(vm.isRunning)
                    .accessibilityIdentifier("assistant.previousLayout")

                    Button {
                        let items = AssistantCard.previewSettings.choices
                        let dark = selected.contains(items[0])
                        if dark == ScriptableStageView.isLightBackdrop(vm.wallpaper) {
                            vm.wallpaper = dark ? .obsidian : .minimal
                        }
                        vm.preview.actionsEnabled = selected.contains(items[1])
                        vm.preview.dialogsEnabled = selected.contains(items[2])
                        step = .done
                    } label: {
                        Text("应用设置")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(vm.isRunning ? accent.opacity(0.4) : accent, in: Capsule())
                    }
                    .buttonStyle(.scritaPressable)
                    .disabled(vm.isRunning)
                    .accessibilityIdentifier("assistant.applySettings")
                }

            case .done:
                Text("已更新预览")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                VStack(spacing: 6) {
                    LabeledContent("尺寸", value: vm.family.displayName)
                    LabeledContent("壁纸", value: vm.wallpaper.label)
                    LabeledContent("组件交互", value: vm.preview.actionsEnabled ? "已开启" : "已关闭")
                    LabeledContent("脚本表单", value: vm.preview.dialogsEnabled ? "已开启" : "已关闭")
                }
                .font(.caption)
                .padding(10)
                .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                HStack(spacing: 8) {
                    Button {
                        layout.removeAll()
                        hasPreferences = false
                        step = .layout
                        vm.isStageCollapsed = true
                    } label: {
                        Text("再选布局")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                    }
                    .buttonStyle(.scritaPressable)

                    Button {
                        vm.appendDraft("请针对\(vm.family.displayName)优化当前脚本，精简文字和间距、适配单色背景，并保留点击入口。")
                        vm.localCard = nil
                        onDraft()
                    } label: {
                        Text("填入优化要求")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(accent, in: Capsule())
                    }
                    .buttonStyle(.scritaPressable)
                }
            }
        }
        .font(.subheadline.weight(.medium))
        .tint(accent)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: step)
    }
}

struct AssistantChoiceView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var vm: StudioViewModel
    let card: AssistantCard
    let accent: Color
    let onDraft: () -> Void
    @State private var selected = Set<String>()
    @State private var note = ""

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            AssistantOptions(card: card, accent: accent, selected: $selected)

            if !card.choices.isEmpty {
                TextField("补充想法或自定义方向…", text: $note, axis: .vertical)
                    .lineLimit(1...3)
                    .font(.subheadline)
                    .padding(10)
                    .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75)
                    )

                let answer = card.reply(selected: selected, note: note)
                Button {
                    guard let answer else { return }
                    vm.appendDraft(answer)
                    vm.localCard = nil
                    onDraft()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.to.line")
                            .font(.caption.weight(.bold))
                        Text("填入对话框")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(answer == nil ? accent.opacity(0.38) : accent, in: Capsule())
                }
                .buttonStyle(.scritaPressable)
                .disabled(answer == nil)
                .accessibilityIdentifier("assistant.useSelection")
            }

            if let doc = card.document {
                DisclosureGroup("API 参考 · " + doc.name) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(doc.summary)
                        Text(verbatim: doc.example)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Button("复制示例") { UIPasteboard.general.string = doc.example }
                            .font(.caption.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                }
                .font(.caption)
            }

            if !card.actions.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                    ForEach(card.actions) { action in
                        Button {
                            vm.perform(action)
                            if action == .report { onDraft() }
                        } label: {
                            Text(vm.actionLabel(action))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75)
                                )
                        }
                        .buttonStyle(.scritaPressable)
                        .disabled(action == .runApp && vm.isRunning)
                        .accessibilityIdentifier("assistant.action." + action.id)
                    }
                }
            }
        }
        .disabled(vm.isGenerating)
        .tint(accent)
    }
}

struct AssistantToolsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var vm: StudioViewModel

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("共享检查摘要", isOn: $vm.shareToolSummary)
                        .accessibilityIdentifier("assistant.shareSummary")
                    DisclosureGroup("检查摘要预览") {
                        Text(verbatim: vm.toolSummary)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    Toggle("启用模型函数调用", isOn: $vm.useFunctionCalling)
                        .accessibilityIdentifier("assistant.functionCalling")
                } header: {
                    Text("仅本次会话")
                } footer: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(vm.shareToolSummary
                             ? "摘要包含尺寸、运行状态、开关和检查编号。"
                             : "不共享检查摘要。对话和代码仍会随指令发送。")
                        Text(vm.useFunctionCalling
                             ? "兼容模型可按需查阅内置文档和已共享的摘要。查阅后可能增加一轮模型费用。"
                             : "模型仍可生成脚本和选项卡。联网、网页与登录由你控制。")
                    }
                }
                Section("全局设置") {
                    NavigationLink {
                        AssistantPreferencesView()
                    } label: {
                        Label("新会话默认值与修复日志", systemImage: "slider.horizontal.3")
                    }
                    .accessibilityIdentifier("assistant.toolDefaults")
                    NavigationLink {
                        KnowledgeSkillsView()
                    } label: {
                        Label("Skills 与知识库", systemImage: "books.vertical")
                    }
                }
                Section("参考资料") {
                    DisclosureGroup("内置文档 · " + String(ScriptableAPIDocItem.all.count) + " 项") {
                        ForEach(ScriptableAPIDocItem.all) { doc in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(doc.name).font(.subheadline.weight(.medium))
                                Text(doc.summary).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("可用的本地操作") {
                    ForEach(StudioAction.allCases) { item in
                        Button(vm.actionLabel(item)) {
                            vm.pendingAssistantAction = item
                            dismiss()
                        }
                        .disabled(item == .runApp && vm.isRunning)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ScritaTheme.canvasBackground(isDark: isDark))
            .navigationTitle("AI 工具")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() }.accessibilityIdentifier("assistant.tools.done") }
            }
        }
    }
}
