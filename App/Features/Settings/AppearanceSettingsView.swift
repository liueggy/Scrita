import SwiftUI
import ScritaCore

struct AppearanceSettingsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    @State private var currentIconName: String? = UIApplication.shared.alternateIconName
    @State private var iconErrorMessage: String?

    private struct AppIconOption: Identifiable {
        let id: String
        let alternateName: String?
        let title: String
        let previewAsset: String

        static let all: [AppIconOption] = [
            AppIconOption(id: "pearl", alternateName: nil, title: "珍珠", previewAsset: "IconPreviewPearl"),
            AppIconOption(id: "dawn", alternateName: "AppIconDawn", title: "晨曦", previewAsset: "IconPreviewDawn"),
            AppIconOption(id: "dusk", alternateName: "AppIconDusk", title: "暮色", previewAsset: "IconPreviewDusk"),
            AppIconOption(id: "tide", alternateName: "AppIconTide", title: "潮汐", previewAsset: "IconPreviewTide"),
        ]
    }

    var body: some View {
        Form {
            Section {
                Picker("外观模式", selection: Binding(
                    get: { store.settings.appearance },
                    set: { store.settings.appearance = $0; store.persistLocalSettings() }
                )) {
                    ForEach(AppearancePreference.allCases) { mode in
                        Text(mode == .system ? "跟随系统" : mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("appearance.mode")

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("主题色")
                        Spacer()
                        Text(store.settings.accentDisplayName)
                            .font(.footnote).foregroundStyle(.secondary)
                        ColorPicker("自定义主题色", selection: customColorBinding, supportsOpacity: false)
                            .labelsHidden().frame(minWidth: 44, minHeight: 44)
                            .accessibilityLabel("自定义主题色")
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 0) { colorChoices }
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) { colorChoices }
                    }
                }
                .padding(.bottom, 4)
            } header: { Text("外观") }

            Section("组件页布局") {
                HStack(spacing: 12) {
                    layoutOption(compact: false)
                    layoutOption(compact: true)
                }
                .padding(.vertical, 4)
            }

            Section("界面与反馈") {
                PreferenceToggle(.motion)
                PreferenceToggle(.haptics)
            }

            Section("应用图标") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8),
                                         count: typeSize.isAccessibilitySize ? 2 : 4), spacing: 12) {
                    ForEach(AppIconOption.all) { option in
                        let active = currentIconName == option.alternateName
                        Button { selectAppIcon(option) } label: {
                            VStack(spacing: 6) {
                                Image(option.previewAsset)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: 58, maxHeight: 58)
                                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .strokeBorder(active ? accent : ScritaTheme.border(isDark: isDark),
                                                          lineWidth: active ? 2.5 : 0.6)
                                    )
                                Text(option.title)
                                    .font(.caption.weight(active ? .semibold : .regular))
                                    .foregroundStyle(active ? accent : Color(.secondaryLabel))
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(option.title + "图标")
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .accessibilityIdentifier("appearance.icon." + option.id)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .scrollContentBackground(.hidden)
        .background(ScritaTheme.canvasBackground(isDark: isDark))
        .navigationTitle(SettingsPage.appearance.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .alert("无法切换图标", isPresented: Binding(get: { iconErrorMessage != nil }, set: { if !$0 { iconErrorMessage = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(iconErrorMessage ?? "")
        }
    }

    private var colorChoices: some View {
        ForEach(AccentPreset.all) { preset in
            let swatch = Color(hex: preset.hex(isDark: isDark))
            let active = store.settings.accentPresetId == preset.id
            Button {
                guard !active else { return }
                ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                store.settings.accentPresetId = preset.id
                store.persistLocalSettings()
            } label: {
                Circle().fill(swatch)
                    .frame(width: 31, height: 31)
                    .overlay {
                        if active {
                            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Color(.systemBackground))
                        }
                    }
                    .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.scritaPressable)
            .accessibilityLabel(preset.name)
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityIdentifier("appearance.color." + preset.id)
        }
    }

    private func layoutOption(compact: Bool) -> some View {
        let active = store.settings.studio.compactLibrary == compact
        let ink = active ? accent : Color.secondary
        let title = compact ? "紧凑" : "卡片"
        return Button {
            guard !active else { return }
            ScritaHaptics.selection(enabled: store.settings.enableHaptics)
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                store.setPreference(.compact, to: compact)
            }
        } label: {
            VStack(spacing: 8) {
                // A schematic preview avoids running user scripts in Settings.
                VStack(alignment: .leading, spacing: 5) {
                    if compact {
                        ForEach(0..<3, id: \.self) { _ in
                            HStack(spacing: 7) {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(ink.opacity(0.25)).frame(width: 24, height: 13)
                                miniLabel(ink: ink)
                            }
                        }
                    } else {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(ink.opacity(0.25)).frame(height: 33)
                            .overlay {
                                Image(systemName: "chart.bar.fill")
                                    .foregroundStyle(ink).font(.system(size: 17))
                            }
                        miniLabel(ink: ink)
                    }
                }
                .frame(maxWidth: 110, minHeight: 50)
                HStack(spacing: 4) {
                    Image(systemName: active ? "checkmark.circle.fill" : "circle")
                    Text(title)
                }
                .font(.subheadline.weight(active ? .semibold : .regular))
                .foregroundStyle(ink)
            }
            .padding(11)
            .frame(maxWidth: .infinity)
            .background(ink.opacity(active ? 0.08 : 0.04), in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14).strokeBorder(ink.opacity(active ? 0.8 : 0.2), lineWidth: active ? 1.5 : 0.75)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.scritaPressable)
        .accessibilityLabel(title)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier(compact ? "appearance.compact" : "appearance.cards")
    }

    private func miniLabel(ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Capsule().fill(ink.opacity(0.55)).frame(height: 4)
            Capsule().fill(ink.opacity(0.22)).frame(maxWidth: 35, maxHeight: 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func selectAppIcon(_ option: AppIconOption) {
        guard UIApplication.shared.supportsAlternateIcons else {
            iconErrorMessage = "当前设备不支持切换应用图标。"
            return
        }
        guard currentIconName != option.alternateName else { return }
        ScritaHaptics.selection(enabled: store.settings.enableHaptics)
        UIApplication.shared.setAlternateIconName(option.alternateName) { error in
            DispatchQueue.main.async {
                if let error {
                    iconErrorMessage = error.localizedDescription
                } else {
                    currentIconName = option.alternateName
                }
            }
        }
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: { Color(hex: store.settings.customAccentHex) },
            set: { newColor in
                store.settings.accentPresetId = "custom"
                store.settings.customAccentHex = newColor.hexString
                store.persistLocalSettings()
            }
        )
    }
}
