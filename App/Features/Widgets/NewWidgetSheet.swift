import SwiftUI
import ScritaCore

struct NewWidgetSheet: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let onCreated: (UUID) -> Void

    @State private var name = "新组件"
    @State private var category = "桌面"
    @State private var family: WidgetFamily = .medium
    @State private var selectedPresetId = GradientPreset.all[0].id
    @State private var initialPrompt = ""

    private let categories = ["桌面", "图表", "锁屏", "数据", "工具"]
    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }
    private var selectedPreset: GradientPreset {
        GradientPreset.all.first(where: { $0.id == selectedPresetId }) ?? GradientPreset.all[0]
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ZStack(alignment: .bottomLeading) {
                        LinearGradient(
                            colors: selectedPreset.hexColors.map { Color(hex: $0) },
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "新组件" : name)
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(family.displayName)
                                    .font(.caption2.monospaced())
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(.white.opacity(0.22), in: Capsule())
                            }
                            Spacer()
                            Text("01")
                                .font(.system(size: 36, weight: .bold, design: .rounded))
                            Text("\(selectedPreset.name) · 交互预览")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .foregroundStyle(.white)
                        .padding(16)
                    }
                    .frame(height: 136)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
                }

                Section("基本信息") {
                    TextField("组件名称", text: $name)

                    Picker("分类", selection: $category) {
                        ForEach(categories, id: \.self) { Text($0).tag($0) }
                    }

                    Picker("默认尺寸", selection: $family) {
                        ForEach(WidgetFamily.primaryStageChoices) { f in
                            Text(f == .accessoryRectangular ? "锁屏" : f.displayName).tag(f)
                        }
                    }
                }

                Section("渐变配色") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(GradientPreset.all) { preset in
                                let active = selectedPresetId == preset.id
                                Button {
                                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                    selectedPresetId = preset.id
                                } label: {
                                    VStack(spacing: 4) {
                                        LinearGradient(
                                            colors: preset.hexColors.map { Color(hex: $0) },
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                        .frame(width: 62, height: 38)
                                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                        .overlay {
                                            if active {
                                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                    .strokeBorder(accent, lineWidth: 2.2)
                                            }
                                        }
                                        Text(preset.name)
                                            .font(.caption2)
                                            .foregroundStyle(active ? accent : .secondary)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("AI 初始指令（可选）") {
                    TextField("例如：做一个带今日步数圆环的极光渐变卡片", text: $initialPrompt, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section {
                    Button {
                        createAndOpen()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: initialPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "plus.square.fill" : "sparkles")
                            Text("创建并进入工作台")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity, minHeight: 22, alignment: .center)
                    }
                    .scritaPrimaryButton(tint: accent)
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                }
            }
            .navigationTitle("新建组件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .onAppear {
            family = store.settings.defaultPreviewFamily
        }
    }

    private func createAndOpen() {
        let finalName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "新组件" : name.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = GradientPreset.makeStarterWidgetCode(name: finalName, preset: selectedPreset)
        let prompt = initialPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let created = store.createProject(
            name: finalName,
            code: code,
            category: category,
            family: family,
            initialPrompt: prompt.isEmpty ? nil : prompt
        )
        ScritaHaptics.success(enabled: store.settings.enableHaptics)
        dismiss()
        onCreated(created.id)
    }
}
