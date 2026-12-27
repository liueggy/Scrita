import SwiftUI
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
                .font(.caption.weight(.medium)).monospacedDigit()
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
    @State private var displayed = ""

    var body: some View {
        Text(verbatim: reduceMotion ? text : displayed)
            .font(.subheadline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .task(id: text) {
                guard !reduceMotion else { displayed = text; return }
                if !text.hasPrefix(displayed) { displayed = "" }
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let card: AssistantCard
    let accent: Color
    @Binding var selected: Set<String>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: card.title).font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                if !card.choices.isEmpty {
                    Text(card.multiple ? "可多选" : "单选")
                        .font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                }
            }
            ForEach(card.choices, id: \.self) { choice in
                let active = selected.contains(choice)
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
                        if active { _ = selected.remove(choice) }
                        else if card.multiple { _ = selected.insert(choice) }
                        else { selected = [choice] }
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: active ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(active ? accent : Color.secondary)
                        Text(verbatim: choice).font(.subheadline).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .frame(minHeight: 42)
                    .background(active ? accent.opacity(0.09) : Color.secondary.opacity(0.07),
                                in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier("assistant.choice." + choice)
            }
        }
    }
}

/// A local, user-driven flow for trying a full card interaction before a
/// provider is configured. Only these two built-in cards may change switches.
struct AssistantLayoutGuide: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var vm: StudioViewModel
    let accent: Color
    let onDraft: () -> Void
    private enum Step { case layout, preferences, done }
    @State private var step = Step.layout
    @State private var selected = Set<String>()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("本地预览", systemImage: "lock")
                Spacer()
                Text("不请求模型")
            }
            .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            if vm.isRunning {
                AssistantActivity(label: "正在预览" + vm.family.displayName, accent: accent)
            }
            switch step {
            case .layout:
                AssistantOptions(card: .lockLayout, accent: accent, selected: $selected)
                Button {
                    guard let index = AssistantCard.lockLayout.choices.firstIndex(where: selected.contains) else { return }
                    vm.perform(AssistantCard.lockLayout.actions[index])
                    let values = [!ScriptableStageView.isLightBackdrop(vm.wallpaper),
                                  vm.preview.actionsEnabled, vm.preview.dialogsEnabled]
                    selected = Set(zip(AssistantCard.previewSettings.choices, values).compactMap { $0.1 ? $0.0 : nil })
                    step = .preferences
                } label: {
                    Label("预览选择", systemImage: "arrow.right").frame(maxWidth: .infinity, minHeight: 32)
                }
                .disabled(selected.isEmpty || vm.isRunning)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("assistant.previewSelection")
            case .preferences:
                AssistantOptions(card: .previewSettings, accent: accent, selected: $selected)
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
                    Text("应用设置").frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
                .disabled(vm.isRunning)
                .accessibilityIdentifier("assistant.applySettings")
            case .done:
                Text("已更新预览").font(.subheadline.weight(.semibold))
                VStack(spacing: 6) {
                    LabeledContent("尺寸", value: vm.family.displayName)
                    LabeledContent("壁纸", value: vm.wallpaper.label)
                    LabeledContent("组件交互", value: vm.preview.actionsEnabled ? "已开启" : "已关闭")
                    LabeledContent("脚本表单", value: vm.preview.dialogsEnabled ? "已开启" : "已关闭")
                }
                .font(.caption)
                HStack {
                    Button("再选布局") {
                        selected.removeAll()
                        step = .layout
                        vm.isStageCollapsed = true
                    }
                    Button("填入优化要求") {
                        vm.appendDraft("请针对\(vm.family.displayName)优化当前脚本，精简文字和间距、适配单色背景，并保留点击入口。")
                        vm.localCard = nil
                        onDraft()
                    }
                }
                .buttonStyle(.bordered)
            }
        }
        .font(.subheadline.weight(.medium))
        .tint(accent)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: step)
    }
}

struct AssistantChoiceView: View {
    @Bindable var vm: StudioViewModel
    let card: AssistantCard
    let accent: Color
    let onDraft: () -> Void
    @State private var selected = Set<String>()
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            AssistantOptions(card: card, accent: accent, selected: $selected)
            if !card.choices.isEmpty {
                TextField("补充想法或自定义方向", text: $note, axis: .vertical)
                    .lineLimit(1...3).font(.subheadline)
                    .padding(10)
                    .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                let answer = card.reply(selected: selected, note: note)
                Button {
                    guard let answer else { return }
                    vm.appendDraft(answer)
                    vm.localCard = nil
                    onDraft()
                } label: {
                    Label("填入对话框", systemImage: "arrow.down.to.line")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 38)
                }
                .buttonStyle(.borderedProminent).tint(accent)
                .disabled(answer == nil)
                .accessibilityIdentifier("assistant.useSelection")
            }
            if let doc = card.document {
                DisclosureGroup("API 参考 · " + doc.name) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(doc.summary)
                        Text(verbatim: doc.example).font(.caption.monospaced()).textSelection(.enabled)
                        Button("复制示例") { UIPasteboard.general.string = doc.example }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                }
                .font(.caption)
            }
            if !card.actions.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 108))], spacing: 8) {
                    ForEach(card.actions) { action in
                        Button {
                            vm.perform(action)
                            if action == .report { onDraft() }
                        } label: {
                            Text(vm.actionLabel(action)).font(.caption.weight(.medium))
                                .frame(maxWidth: .infinity, minHeight: 32)
                        }
                        .buttonStyle(.bordered)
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
    @Bindable var vm: StudioViewModel

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("允许共享检查摘要", isOn: $vm.shareToolSummary)
                        .accessibilityIdentifier("assistant.shareSummary")
                    Text(verbatim: vm.toolSummary).font(.caption.monospaced()).textSelection(.enabled)
                } header: {
                    Text("本次工作室会话")
                } footer: {
                    Text("摘要只包含尺寸、运行状态、开关和检查编号。代码与对话仍随请求发送。修复时的日志由设置单独控制。")
                }
                Section {
                    Toggle("启用模型函数调用", isOn: $vm.useFunctionCalling)
                        .accessibilityIdentifier("assistant.functionCalling")
                } header: {
                    Text("OpenAI 兼容服务商")
                } footer: {
                    Text(vm.useFunctionCalling
                         ? "模型可按需查阅内置文档和获准共享的摘要。查阅后会追加一轮模型请求，可能产生费用。选项卡不会追加请求。"
                         : "默认使用普通对话和选项卡。开启摘要共享时，每次发送会自动附上上方摘要。函数调用仅在本次工作室会话中有效。")
                }
                Section {
                    Text("AI 可以查阅内置 API 示例、生成脚本和提出选项。点击选项后可以修改内容，再决定是否发送。")
                    Text("联网、网页、登录由你控制。请勿在聊天中输入令牌或密码。")
                }
                .font(.subheadline)
                Section("可查阅的 API") {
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
            .navigationTitle("AI 工具")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}
