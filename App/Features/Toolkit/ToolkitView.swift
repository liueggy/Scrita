import SwiftUI
import UIKit
import ScritaCore

struct ToolkitView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    enum ToolSection: String, CaseIterable, Identifiable {
        case themes = "主题"
        case symbols = "图标"
        case api = "接口"
        case references = "参考"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .themes: return "paintpalette"
            case .symbols: return "sparkles.square.filled.on.square"
            case .api: return "network"
            case .references: return "book.closed"
            }
        }
    }

    @State private var activeSection: ToolSection = .themes
    @State private var toastText: String?
    @State private var navigationPath: [UUID] = []

    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { store.accentColor(isDark: isDark) }

    private var segmentItems: [ScritaSegmentItem<ToolSection>] {
        ToolSection.allCases.map {
            ScritaSegmentItem(id: $0, title: $0.rawValue, symbol: $0.symbol)
        }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 10) {
                ScritaSegmentedBar(items: segmentItems, selection: $activeSection, accent: accent, height: 36)
                    .padding(.horizontal, 16)
                    .padding(.top, 4)

                Group {
                    switch activeSection {
                    case .themes:
                        ThemeStudioSection(accent: accent, onCopy: showToast) { project in
                            navigationPath.append(project.id)
                        }
                    case .symbols:
                        IconsLibrarySection(accent: accent, onCopy: showToast)
                    case .api:
                        APITesterSection(accent: accent, onCopy: showToast) { navigationPath.append($0.id) }
                    case .references:
                        ReferencesAndDocsSection(accent: accent, onCopy: showToast)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(ScritaTheme.canvasBackground(isDark: isDark))
            .navigationTitle("工具")
            .navigationBarTitleDisplayMode(.inline)
            .scritaEntrance()
            .navigationDestination(for: UUID.self) { id in
                StudioView(projectId: id)
            }
            .overlay(alignment: .bottom) {
                if let toastText {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(toastText)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .scritaControlCapsule(interactive: false)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }

    private func showToast(_ text: String) {
        ScritaHaptics.success(enabled: store.settings.enableHaptics)
        withAnimation(.spring(duration: 0.25)) { toastText = text }
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            await MainActor.run {
                if toastText == text {
                    withAnimation(.easeOut(duration: 0.2)) { toastText = nil }
                }
            }
        }
    }
}

private struct ThemeStudioSection: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    let accent: Color
    let onCopy: (String) -> Void
    let onCreateProject: (WidgetProject) -> Void

    @State private var selectedPresetId = ThemePreset.all[1].id
    @State private var bgColor = Color(hex: ThemePreset.all[1].background)
    @State private var fgColor = Color(hex: ThemePreset.all[1].foreground)
    @State private var mutedColor = Color(hex: ThemePreset.all[1].muted)
    @State private var lineColor = Color(hex: ThemePreset.all[1].line)
    @State private var accentTokenColor = Color(hex: ThemePreset.all[1].accent)

    private var isDark: Bool { colorScheme == .dark }

    private var generatedJS: String {
        ThemePreset.themeBlock(
            background: bgColor.hexString,
            foreground: fgColor.hexString,
            muted: mutedColor.hexString,
            line: lineColor.hexString,
            accent: accentTokenColor.hexString
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                // Live flat editorial card preview (zero gradients)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("THEME / TOKENS")
                            .font(.caption.monospaced().weight(.semibold))
                            .foregroundStyle(mutedColor)
                        Spacer()
                        Text("FLAT")
                            .font(.caption2.monospaced().weight(.bold))
                            .foregroundStyle(accentTokenColor)
                    }
                    Spacer()
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("18MS")
                            .font(.system(size: 38, weight: .bold, design: .monospaced))
                            .foregroundStyle(fgColor)
                        Circle()
                            .fill(accentTokenColor)
                            .frame(width: 9, height: 9)
                    }
                    HStack(spacing: 5) {
                        ForEach(0..<16, id: \.self) { idx in
                            Circle()
                                .fill(idx < 10 ? fgColor : lineColor)
                                .frame(width: 7, height: 7)
                        }
                        Spacer()
                    }
                    Text("\(bgColor.hexString) · \(fgColor.hexString) · \(accentTokenColor.hexString)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(mutedColor)
                        .lineLimit(1)
                }
                .padding(16)
                .frame(height: 152)
                .background(bgColor, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(lineColor, lineWidth: 1)
                )

                // Flat color tokens picker
                VStack(spacing: 10) {
                    tokenRow("背景", selection: $bgColor)
                    Divider()
                    tokenRow("主色", selection: $fgColor)
                    Divider()
                    tokenRow("强调色", selection: $accentTokenColor)
                }
                .padding(14)
                .scritaCardSurface(cornerRadius: 18)

                // Flat presets
                VStack(alignment: .leading, spacing: 8) {
                    Text("主题预设")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(ThemePreset.all) { preset in
                                let active = selectedPresetId == preset.id
                                Button {
                                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                    selectedPresetId = preset.id
                                    bgColor = Color(hex: preset.background)
                                    fgColor = Color(hex: preset.foreground)
                                    mutedColor = Color(hex: preset.muted)
                                    lineColor = Color(hex: preset.line)
                                    accentTokenColor = Color(hex: preset.accent)
                                } label: {
                                    VStack(spacing: 5) {
                                        ZStack(alignment: .bottomLeading) {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(Color(hex: preset.background))
                                            HStack(spacing: 4) {
                                                RoundedRectangle(cornerRadius: 2)
                                                    .fill(Color(hex: preset.foreground))
                                                    .frame(width: 24, height: 4)
                                                Circle()
                                                    .fill(Color(hex: preset.accent))
                                                    .frame(width: 7, height: 7)
                                            }
                                            .padding(8)
                                        }
                                        .frame(width: 68, height: 42)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .strokeBorder(active ? accent : ScritaTheme.border(isDark: isDark), lineWidth: active ? 2 : 0.75)
                                        )
                                        Text(preset.name)
                                            .font(.caption2.weight(active ? .semibold : .regular))
                                            .foregroundStyle(active ? accent : .secondary)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // Generated JS block
                VStack(alignment: .leading, spacing: 10) {
                    Text("Scriptable 主题代码")
                        .font(.subheadline.weight(.semibold))
                    Text(generatedJS)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(ScritaTheme.subtleFill(isDark: isDark), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = generatedJS
                            onCopy("已复制主题 JS")
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "doc.on.doc")
                                Text("复制主题")
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .center)
                            .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            let preset = ThemePreset(
                                id: "custom-\(Int(Date().timeIntervalSince1970))",
                                name: "自定义主题",
                                background: bgColor.hexString,
                                foreground: fgColor.hexString,
                                muted: mutedColor.hexString,
                                line: lineColor.hexString,
                                accent: accentTokenColor.hexString
                            )
                            let code = ThemePreset.makeStarterWidgetCode(name: "主题卡片", preset: preset)
                            let project = store.createProject(name: "主题卡片", code: code, category: "桌面")
                            onCreateProject(project)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus.square")
                                Text("创建组件")
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .center)
                            .background(accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14)
                .scritaCardSurface(cornerRadius: 18)
            }
            .padding(16)
        }
    }

    private func tokenRow(_ title: String, selection: Binding<Color>) -> some View {
        HStack {
            Text(title)
                .font(.subheadline.weight(.medium))
            Spacer()
            Text(selection.wrappedValue.hexString)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
            ColorPicker("", selection: selection, supportsOpacity: false)
                .labelsHidden()
                .frame(width: 28, height: 28)
        }
    }
}

private struct IconsLibrarySection: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    let accent: Color
    let onCopy: (String) -> Void

    enum IconSource: String, CaseIterable, Identifiable {
        case sfSymbols = "SF Symbols"
        case vector = "矢量 (MIT)"
        var id: String { rawValue }
    }

    @State private var source: IconSource = .sfSymbols
    @State private var query = ""
    @State private var selectedSymbol = "bolt.fill"
    @State private var selectedVectorId = VectorIconCatalog.all[0].id
    @State private var tintColor = Color(hex: "#F5F3EE")
    @State private var iconSize = 24

    private var isDark: Bool { colorScheme == .dark }

    private var selectedVector: VectorIconItem {
        VectorIconCatalog.all.first(where: { $0.id == selectedVectorId }) ?? VectorIconCatalog.all[0]
    }

    private var filteredCategories: [SFSymbolCategory] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return SFSymbolCatalog.categories }
        return SFSymbolCatalog.categories.compactMap { cat in
            let matches = cat.symbols.filter { $0.lowercased().contains(q) }
            return matches.isEmpty ? nil : SFSymbolCategory(id: cat.id, title: cat.title, symbols: matches)
        }
    }

    private var filteredVectors: [VectorIconItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return VectorIconCatalog.all }
        return VectorIconCatalog.all.filter { $0.name.lowercased().contains(q) || $0.category.lowercased().contains(q) }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ScritaSegmentedBar(
                    items: IconSource.allCases.map { ScritaSegmentItem(id: $0, title: $0.rawValue) },
                    selection: $source,
                    accent: accent,
                    height: 34
                )

                // Flat matte inspector swatch (zero gradients)
                HStack(spacing: 12) {
                    Group {
                        if source == .sfSymbols {
                            Image(systemName: selectedSymbol)
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(tintColor)
                        } else {
                            Image(systemName: mappedSymbol(for: selectedVector.id))
                                .font(.system(size: 24, weight: .regular))
                                .foregroundStyle(tintColor)
                        }
                    }
                    .frame(width: 58, height: 58)
                    .background(Color(hex: "#141413"), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(source == .sfSymbols ? selectedSymbol : "icon_\(selectedVector.id) (24×24 Path)")
                            .font(.caption.monospaced().weight(.semibold))
                            .lineLimit(1)
                        HStack(spacing: 10) {
                            ColorPicker("", selection: $tintColor, supportsOpacity: false)
                                .labelsHidden()
                                .frame(width: 24, height: 24)
                            Stepper("\(iconSize)pt", value: $iconSize, in: 12...48, step: 2)
                                .font(.caption.monospaced())
                                .fixedSize()
                        }
                    }
                    Spacer()
                }
                .padding(12)
                .scritaCardSurface(cornerRadius: 18)

                HStack(spacing: 10) {
                    Button {
                        UIPasteboard.general.string = source == .sfSymbols ? selectedSymbol : selectedVector.name
                        onCopy("已复制名称")
                    } label: {
                        Text("复制名称")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                            .frame(maxWidth: .infinity, minHeight: 32, alignment: .center)
                            .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        if source == .sfSymbols {
                            UIPasteboard.general.string = SFSymbolCatalog.jsSnippet(for: selectedSymbol, size: iconSize, hexColor: tintColor.hexString)
                            onCopy("已复制 SFSymbol JS")
                        } else {
                            UIPasteboard.general.string = VectorIconCatalog.jsSnippet(for: selectedVector, size: iconSize, hexColor: tintColor.hexString)
                            onCopy("已复制离线矢量 JS")
                        }
                    } label: {
                        Text(source == .sfSymbols ? "复制 SFSymbol JS" : "复制矢量 JS")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 32, alignment: .center)
                            .background(accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(source == .sfSymbols ? "搜索 112 个 SF Symbols" : "搜索 20 个离线矢量图标", text: $query)
                        .font(.subheadline)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .scritaCardSurface(cornerRadius: 12)

                if source == .sfSymbols {
                    ForEach(filteredCategories) { cat in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(cat.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)

                            LazyVGrid(columns: columns, spacing: 10) {
                                ForEach(cat.symbols, id: \.self) { symbol in
                                    let active = selectedSymbol == symbol
                                    Button {
                                        ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                        selectedSymbol = symbol
                                    } label: {
                                        VStack(spacing: 6) {
                                            Image(systemName: symbol)
                                                .font(.system(size: 20))
                                                .foregroundStyle(active ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                                            Text(symbol.split(separator: ".").first.map(String.init) ?? symbol)
                                                .font(.system(size: 9, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(active ? accent.opacity(0.12) : ScritaTheme.cardBackground(isDark: isDark), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(active ? accent : ScritaTheme.border(isDark: isDark), lineWidth: active ? 1.4 : 0.75)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                } else {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(filteredVectors) { item in
                            let active = selectedVectorId == item.id
                            Button {
                                ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                selectedVectorId = item.id
                            } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: mappedSymbol(for: item.id))
                                        .font(.system(size: 20))
                                        .foregroundStyle(active ? accent : ScritaTheme.inkPrimary(isDark: isDark))
                                    Text(item.name)
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(active ? accent.opacity(0.12) : ScritaTheme.cardBackground(isDark: isDark), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(active ? accent : ScritaTheme.border(isDark: isDark), lineWidth: active ? 1.4 : 0.75)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    private func mappedSymbol(for id: String) -> String {
        switch id {
        case "zap": return "bolt"
        case "sun": return "sun.max"
        case "moon": return "moon"
        case "clock": return "clock"
        case "check-circle": return "checkmark.circle"
        case "plus": return "plus"
        case "minus": return "minus"
        case "arrow-up-right": return "arrow.up.right"
        case "refresh": return "arrow.clockwise"
        case "calendar": return "calendar"
        case "activity": return "waveform.path.ecg"
        case "bar-chart": return "chart.bar"
        case "battery": return "battery.75"
        case "terminal": return "terminal"
        case "code": return "chevron.left.forwardslash.chevron.right"
        case "layers": return "square.3.layers.3d"
        case "bell": return "bell"
        case "bookmark": return "bookmark"
        case "target": return "target"
        case "flame": return "flame"
        default: return "square"
        }
    }
}

private struct APITesterSection: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    let accent: Color
    let onCopy: (String) -> Void

    let onCreateProject: (WidgetProject) -> Void
    @State private var transport = PreviewHTTP()
    @State private var activeRequest: PreviewRun?
    @State private var bodyText = ""
    @State private var confirmWrite = false
    @State private var confirmCreate = false
    @State private var urlText = "https://api.github.com/zen"
    @State private var method = "GET"
    @State private var headerKey = ""
    @State private var headerValue = ""
    private var isLoading: Bool { activeRequest != nil }
    private var hasBody: Bool { ["POST", "PUT", "PATCH"].contains(method) }
    private var recipe: RequestRecipe? { RequestRecipe(address: urlText, method: method, header: headerKey) }
    @State private var statusCode: Int?
    @State private var latencyMs: Int?
    @State private var responseBody = ""
    @State private var errorText: String?

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Picker("Method", selection: $method) {
                            Text("GET").tag("GET")
                            Text("POST").tag("POST")
                            Text("PUT").tag("PUT")
                            Text("PATCH").tag("PATCH")
                            Text("DELETE").tag("DELETE")
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .padding(.horizontal, 6)
                        .frame(height: 30)
                        .background(ScritaTheme.subtleFill(isDark: isDark), in: RoundedRectangle(cornerRadius: 8))

                        TextField("https://api.example.com/data", text: $urlText)
                            .font(.caption.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                    }

                    Divider()

                    HStack(spacing: 8) {
                        TextField("Header 键（可选）", text: $headerKey)
                            .font(.caption.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        SecureField("请求头完整值", text: $headerValue)
                            .font(.caption.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    if hasBody {
                        Divider()
                        TextField("JSON 正文（可选）", text: $bodyText, axis: .vertical)
                            .lineLimit(3...8)
                            .font(.caption.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .privacySensitive()
                    }
                    HStack(spacing: 8) {
                        Button {
                            if isLoading { cancel() }
                            else if method != "GET" { confirmWrite = true }
                            else { Task { await sendTestRequest() } }
                        } label: {
                            HStack(spacing: 6) {
                                if isLoading {
                                    ProgressView().controlSize(.small).tint(.white)
                                } else {
                                    Image(systemName: "paperplane.fill")
                                }
                                Text(isLoading ? "取消请求" : "发送")
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .center)
                            .background(accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(!isLoading && urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Button {
                            guard let recipe else { errorText = "请提供有效的 HTTPS 地址"; return }
                            UIPasteboard.general.string = recipe.code
                            onCopy("已复制组件 JS，未包含查询、请求头值和正文")
                        } label: {
                            Text("生成 JS")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                .padding(.horizontal, 14)
                                .frame(minHeight: 34, alignment: .center)
                                .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14)
                .scritaCardSurface(cornerRadius: 18)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button("清除会话", role: .destructive) { clearSession() }
                        Spacer()
                        Button {
                            confirmCreate = true
                        } label: {
                            Label("在工作室创建组件", systemImage: "plus.square")
                        }
                        .disabled(recipe == nil || isLoading)
                    }
                    .font(.subheadline.weight(.medium))
                    Text("请求在接口页内共用临时登录会话。生成代码仅保留网址路径、方法和请求头名称，其他值在运行时填写。请勿在路径中放入密钥。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .scritaCardSurface(cornerRadius: 18)

                if statusCode != nil || errorText != nil {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            if let statusCode {
                                Text("HTTP \(statusCode)")
                                    .font(.caption.monospaced().weight(.bold))
                                    .foregroundStyle(statusCode < 400 ? Color.green : Color.red)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background((statusCode < 400 ? Color.green : Color.red).opacity(0.14), in: Capsule())
                            }
                            if let latencyMs {
                                Text("\(latencyMs)ms")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if !responseBody.isEmpty {
                                Button {
                                    UIPasteboard.general.string = RequestCodeGenerator.compactSchemaSummary(from: responseBody)
                                    onCopy("已复制精简 Schema")
                                } label: {
                                    Text("精简 Schema")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(accent)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    UIPasteboard.general.string = responseBody
                                    onCopy("已复制响应")
                                } label: {
                                    Text("复制")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if let errorText {
                            Text(errorText)
                                .font(.caption.monospaced())
                                .foregroundStyle(.red)
                        } else {
                            ScrollView {
                                Text(verbatim: String(responseBody.prefix(32_768)) + (responseBody.count > 32_768 ? "\n… 仅预览前 32,768 个字符，复制可获取完整响应。" : ""))
                                    .privacySensitive()
                                    .font(.caption.monospaced())
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(minHeight: 120, maxHeight: 280)
                            .padding(10)
                            .background(ScritaTheme.subtleFill(isDark: isDark), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .padding(14)
                    .scritaCardSurface(cornerRadius: 18)
                }
            }
            .padding(16)
        }
        .onChange(of: urlText) { old, new in
            let before = URLComponents(string: old)
            let after = URLComponents(string: new)
            if before?.host != after?.host || before?.port != after?.port || before?.scheme != after?.scheme {
                headerValue = ""
                bodyText = ""
            }
        }
        .onDisappear { clearSession() }
        .confirmationDialog("确认发送 \(method) 请求？此操作可能修改服务器数据。", isPresented: $confirmWrite, titleVisibility: .visible) {
            Button("发送", role: .destructive) { Task { await sendTestRequest() } }
            Button("取消", role: .cancel) {}
        }
        .confirmationDialog("将以下路径保存到新组件？\n\(recipe?.endpoint ?? "")", isPresented: $confirmCreate, titleVisibility: .visible) {
            Button("创建并打开") {
                guard let recipe else { return }
                let project = store.createProject(name: "\(method) 接口", code: recipe.code, category: "工具", family: .medium)
                onCreateProject(project)
            }
            Button("取消", role: .cancel) {}
        }
    }

    private func cancel() {
        activeRequest?.cancel()
        activeRequest = nil
    }

    private func clearSession() {
        cancel()
        transport = PreviewHTTP()
        headerValue = ""
        bodyText = ""
        urlText = recipe?.endpoint ?? ""
        responseBody = ""
        statusCode = nil
        latencyMs = nil
        errorText = nil
    }

    private func sendTestRequest() async {
        guard !isLoading else { return }
        statusCode = nil
        latencyMs = nil
        errorText = nil
        responseBody = ""
        guard let recipe else { errorText = "请提供有效的 HTTPS 地址"; return }
        var headers: [String: String] = [:]
        if !recipe.header.isEmpty { headers[recipe.header] = headerValue }
        var input: [String: Any] = [
            "url": urlText.trimmingCharacters(in: .whitespacesAndNewlines),
            "method": method
        ]
        if hasBody && !bodyText.isEmpty {
            guard (try? JSONSerialization.jsonObject(with: Data(bodyText.utf8), options: [.fragmentsAllowed])) != nil else {
                errorText = "JSON 格式不正确，请检查正文"
                return
            }
            if recipe.header.lowercased() != "content-type" { headers["Content-Type"] = "application/json" }
            input["body"] = bodyText
        }
        input["headers"] = headers
        guard let data = try? JSONSerialization.data(withJSONObject: input) else { errorText = "无法编码请求"; return }
        let run = PreviewRun()
        activeRequest = run
        let client = transport
        let limit = Double(store.settings.scriptTimeoutSeconds)
        let start = Date()
        let result = await Task.detached(priority: .userInitiated) {
            client.fetch(String(decoding: data, as: UTF8.self), enabled: true, timeout: limit, run: run) { _ in }
        }.value
        guard activeRequest === run else { return }
        activeRequest = nil
        latencyMs = max(1, Int(Date().timeIntervalSince(start) * 1000))
        statusCode = result.statusCode == 0 ? nil : result.statusCode
        errorText = result.error
        if let obj = try? JSONSerialization.jsonObject(with: Data(result.body.utf8)),
           let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]) {
            responseBody = String(decoding: pretty, as: UTF8.self)
        } else {
            responseBody = result.body
        }
        ScritaHaptics.light(enabled: store.settings.enableHaptics)
    }
}

private struct ReferencesAndDocsSection: View {
    @Environment(\.colorScheme) private var colorScheme
    let accent: Color
    let onCopy: (String) -> Void
    @State private var query = ""
    @State private var expandedIds = Set<String>(["listwidget", "interactive-controls"])

    private var isDark: Bool { colorScheme == .dark }

    private var items: [ScriptableAPIDocItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return ScriptableAPIDocItem.all }
        return ScriptableAPIDocItem.all.filter {
            $0.name.lowercased().contains(q) ||
            $0.signature.lowercased().contains(q) ||
            $0.summary.lowercased().contains(q)
        }
    }

    private var refs: [OpenSourceReference] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return OpenSourceReference.all }
        return OpenSourceReference.all.filter {
            $0.name.lowercased().contains(q) ||
            $0.summary.lowercased().contains(q) ||
            $0.category.lowercased().contains(q)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索 API、开源图标库或参考项目", text: $query)
                        .font(.subheadline)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .scritaCardSurface(cornerRadius: 12)

                if !refs.isEmpty {
                    Text("开源项目与图标库")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)

                    ForEach(refs) { ref in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text(ref.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                Text(ref.license)
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(accent)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(accent.opacity(0.12), in: Capsule())
                                Spacer()
                                Button {
                                    UIPasteboard.general.string = ref.url
                                    onCopy("已复制链接")
                                } label: {
                                    Text("复制链接")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                        .padding(.horizontal, 10)
                                        .frame(height: 26, alignment: .center)
                                        .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            Text(ref.summary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(ref.scriptableNote)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.tertiary)
                        }
                        .padding(14)
                        .scritaCardSurface(cornerRadius: 16)
                    }
                }

                if !items.isEmpty {
                    Text("Scriptable API 速查")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                        .padding(.top, 4)

                    ForEach(items) { item in
                        let isExpanded = expandedIds.contains(item.id)
                        VStack(alignment: .leading, spacing: 8) {
                            Button {
                                withAnimation(.spring(duration: 0.22)) {
                                    if isExpanded { expandedIds.remove(item.id) } else { expandedIds.insert(item.id) }
                                }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                        Text(item.signature)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(accent)
                                    }
                                    Spacer()
                                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .buttonStyle(.plain)

                            Text(item.summary)
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            if isExpanded {
                                VStack(alignment: .trailing, spacing: 6) {
                                    Text(item.example)
                                        .font(.caption.monospaced())
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(10)
                                        .background(ScritaTheme.subtleFill(isDark: isDark), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                                    Button {
                                        UIPasteboard.general.string = item.example
                                        onCopy("已复制示例")
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: "doc.on.doc")
                                            Text("复制示例")
                                        }
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                        .padding(.horizontal, 12)
                                        .frame(height: 28, alignment: .center)
                                        .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(14)
                        .scritaCardSurface(cornerRadius: 16)
                    }
                }
            }
            .padding(16)
        }
    }
}
