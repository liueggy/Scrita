import SwiftUI
import UIKit
import ScritaCore

struct ToolkitView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    enum ToolSection: String, CaseIterable, Identifiable {
        case gradient = "渐变"
        case symbols = "图标"
        case api = "接口"
        case docs = "速查"
        var id: String { rawValue }
    }

    @State private var activeSection: ToolSection = .gradient
    @State private var toastText: String?
    @State private var navigationPath: [UUID] = []

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 10) {
                Picker("工具", selection: $activeSection) {
                    ForEach(ToolSection.allCases) { sec in
                        Text(sec.rawValue).tag(sec)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 4)

                Group {
                    switch activeSection {
                    case .gradient:
                        GradientStudioSection(accent: accent, onCopy: showToast) { project in
                            navigationPath.append(project.id)
                        }
                    case .symbols:
                        SFSymbolsSection(accent: accent, onCopy: showToast)
                    case .api:
                        APITesterSection(accent: accent, onCopy: showToast)
                    case .docs:
                        APICheatSheetSection(accent: accent, onCopy: showToast)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("工具")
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

private struct GradientStudioSection: View {
    @Environment(ScritaStore.self) private var store
    let accent: Color
    let onCopy: (String) -> Void
    let onCreateProject: (WidgetProject) -> Void

    @State private var selectedPresetId = GradientPreset.all[1].id
    @State private var color1 = Color(hex: GradientPreset.all[1].hexColors[0])
    @State private var color2 = Color(hex: GradientPreset.all[1].hexColors[1])
    @State private var color3 = Color(hex: GradientPreset.all[1].hexColors[2])
    @State private var angleIndex = 0

    private let angles: [(name: String, start: WidgetPointValue, end: WidgetPointValue)] = [
        ("斜向", WidgetPointValue(x: 0, y: 0), WidgetPointValue(x: 1, y: 1)),
        ("垂直", WidgetPointValue(x: 0, y: 0), WidgetPointValue(x: 0, y: 1)),
        ("水平", WidgetPointValue(x: 0, y: 0.5), WidgetPointValue(x: 1, y: 0.5)),
        ("反斜", WidgetPointValue(x: 0, y: 1), WidgetPointValue(x: 1, y: 0))
    ]

    private var generatedJS: String {
        GradientPreset.generateScriptableJS(
            hexColors: [color1.hexString, color2.hexString, color3.hexString],
            locations: [0, 0.5, 1],
            start: angles[angleIndex].start,
            end: angles[angleIndex].end
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                // Live Widget Preview
                let ang = angles[angleIndex]
                ZStack(alignment: .bottomLeading) {
                    LinearGradient(
                        colors: [color1, color2, color3],
                        startPoint: UnitPoint(x: ang.start.x, y: ang.start.y),
                        endPoint: UnitPoint(x: ang.end.x, y: ang.end.y)
                    )
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: "sparkles")
                                .font(.caption.weight(.bold))
                            Text("渐变预览")
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Text(ang.name)
                                .font(.caption2.monospaced())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(.white.opacity(0.22), in: Capsule())
                        }
                        Spacer()
                        Text("\(color1.hexString) → \(color2.hexString) → \(color3.hexString)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.white.opacity(0.86))
                    }
                    .foregroundStyle(.white)
                    .padding(16)
                }
                .frame(height: 146)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(.white.opacity(0.18), lineWidth: 0.75)
                )

                // Color & Angle controls
                VStack(spacing: 12) {
                    HStack {
                        Text("色标")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        HStack(spacing: 14) {
                            ColorPicker("", selection: $color1, supportsOpacity: false).labelsHidden()
                            ColorPicker("", selection: $color2, supportsOpacity: false).labelsHidden()
                            ColorPicker("", selection: $color3, supportsOpacity: false).labelsHidden()
                        }
                    }

                    Divider()

                    HStack(spacing: 6) {
                        Text("方向")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        ForEach(angles.indices, id: \.self) { idx in
                            Button(angles[idx].name) {
                                ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                angleIndex = idx
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .foregroundStyle(angleIndex == idx ? .white : .secondary)
                            .background(angleIndex == idx ? AnyShapeStyle(accent) : AnyShapeStyle(Color(.tertiarySystemFill)), in: Capsule())
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
                .scritaCardSurface(cornerRadius: 18)

                // Presets
                VStack(alignment: .leading, spacing: 8) {
                    Text("预设")
                        .font(.subheadline.weight(.semibold))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(GradientPreset.all) { preset in
                                let active = selectedPresetId == preset.id
                                Button {
                                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                                    selectedPresetId = preset.id
                                    color1 = Color(hex: preset.hexColors[0])
                                    color2 = Color(hex: preset.hexColors[min(1, preset.hexColors.count - 1)])
                                    color3 = Color(hex: preset.hexColors[min(2, preset.hexColors.count - 1)])
                                } label: {
                                    VStack(spacing: 5) {
                                        LinearGradient(
                                            colors: preset.hexColors.map { Color(hex: $0) },
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                        .frame(width: 68, height: 42)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .overlay {
                                            if active {
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .strokeBorder(accent, lineWidth: 2)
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
                    }
                }

                // Generated Scriptable JS
                VStack(alignment: .leading, spacing: 10) {
                    Text("Scriptable 代码")
                        .font(.subheadline.weight(.semibold))
                    Text(generatedJS)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = generatedJS
                            onCopy("已复制渐变 JS")
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "doc.on.doc")
                                Text("复制代码")
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 22)
                        }
                        .scritaSecondaryButton()

                        Button {
                            let preset = GradientPreset(
                                id: "custom-\(Int(Date().timeIntervalSince1970))",
                                name: "自定义渐变",
                                hexColors: [color1.hexString, color2.hexString, color3.hexString],
                                startPoint: angles[angleIndex].start,
                                endPoint: angles[angleIndex].end
                            )
                            let code = GradientPreset.makeStarterWidgetCode(name: "渐变卡片", preset: preset)
                            let project = store.createProject(name: "渐变卡片", code: code, category: "桌面")
                            onCreateProject(project)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus.square")
                                Text("创建组件")
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 22)
                        }
                        .scritaPrimaryButton(tint: accent)
                    }
                }
                .padding(14)
                .scritaCardSurface(cornerRadius: 18)
            }
            .padding(16)
        }
    }
}

private struct SFSymbolsSection: View {
    @Environment(ScritaStore.self) private var store
    let accent: Color
    let onCopy: (String) -> Void

    @State private var query = ""
    @State private var selectedSymbol = "sparkles"
    @State private var tintColor = Color.white
    @State private var iconSize = 22

    private var filteredCategories: [SFSymbolCategory] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return SFSymbolCatalog.categories }
        return SFSymbolCatalog.categories.compactMap { cat in
            let matches = cat.symbols.filter { $0.lowercased().contains(q) }
            return matches.isEmpty ? nil : SFSymbolCategory(id: cat.id, title: cat.title, symbols: matches)
        }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                // Inspector header
                HStack(spacing: 12) {
                    Image(systemName: selectedSymbol)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(tintColor)
                        .frame(width: 58, height: 58)
                        .background(
                            LinearGradient(colors: [Color(hex: "#4C1D95"), Color(hex: "#1E1B4B")], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )

                    VStack(alignment: .leading, spacing: 6) {
                        Text(selectedSymbol)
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
                        UIPasteboard.general.string = selectedSymbol
                        onCopy("已复制图标名")
                    } label: {
                        Text("复制名称")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .scritaSecondaryButton()

                    Button {
                        UIPasteboard.general.string = SFSymbolCatalog.jsSnippet(for: selectedSymbol, size: iconSize, hexColor: tintColor.hexString)
                        onCopy("已复制 SFSymbol JS")
                    } label: {
                        Text("复制 Scriptable JS")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .scritaPrimaryButton(tint: accent)
                }

                // Search bar
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索图标（如 battery、chart、sun）", text: $query)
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
                                            .foregroundStyle(active ? accent : .primary)
                                        Text(symbol.split(separator: ".").first.map(String.init) ?? symbol)
                                            .font(.system(size: 9, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(active ? accent.opacity(0.14) : Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(active ? accent : Color(.separator).opacity(0.5), lineWidth: active ? 1.2 : 0.5)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
    }
}

private struct APITesterSection: View {
    @Environment(ScritaStore.self) private var store
    let accent: Color
    let onCopy: (String) -> Void

    @State private var urlText = "https://api.github.com/zen"
    @State private var method = "GET"
    @State private var headerKey = ""
    @State private var headerValue = ""
    @State private var isLoading = false
    @State private var statusCode: Int?
    @State private var latencyMs: Int?
    @State private var responseBody = ""
    @State private var errorText: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Picker("Method", selection: $method) {
                            Text("GET").tag("GET")
                            Text("POST").tag("POST")
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))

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
                        TextField("值", text: $headerValue)
                            .font(.caption.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    HStack(spacing: 10) {
                        Button {
                            Task { await sendTestRequest() }
                        } label: {
                            HStack(spacing: 6) {
                                if isLoading {
                                    ProgressView().controlSize(.small).tint(.white)
                                } else {
                                    Image(systemName: "paperplane.fill")
                                }
                                Text(isLoading ? "请求中…" : "发送请求")
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 22)
                        }
                        .scritaPrimaryButton(tint: accent)
                        .disabled(isLoading || urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Button {
                            var headers: [String: String] = [:]
                            let k = headerKey.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !k.isEmpty { headers[k] = headerValue }
                            let code = RequestCodeGenerator.generateScriptableRequestJS(url: urlText.trimmingCharacters(in: .whitespacesAndNewlines), method: method, headers: headers)
                            UIPasteboard.general.string = code
                            onCopy("已复制 Request JS")
                        } label: {
                            Text("生成代码")
                                .font(.subheadline.weight(.semibold))
                        }
                        .scritaSecondaryButton()
                    }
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
                                Text("\(latencyMs) ms")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if !responseBody.isEmpty {
                                Button("复制响应") {
                                    UIPasteboard.general.string = responseBody
                                    onCopy("已复制响应体")
                                }
                                .font(.caption.weight(.semibold))
                            }
                        }

                        if let errorText {
                            Text(errorText)
                                .font(.caption.monospaced())
                                .foregroundStyle(.red)
                        } else {
                            ScrollView {
                                Text(responseBody)
                                    .font(.caption.monospaced())
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(minHeight: 120, maxHeight: 280)
                            .padding(10)
                            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .padding(14)
                    .scritaCardSurface(cornerRadius: 18)
                }
            }
            .padding(16)
        }
    }

    private func sendTestRequest() async {
        guard let url = URL(string: urlText.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            errorText = "URL 格式不正确"
            return
        }
        isLoading = true
        statusCode = nil
        latencyMs = nil
        errorText = nil
        responseBody = ""
        let start = Date()

        var req = URLRequest(url: url, timeoutInterval: 10)
        req.httpMethod = method
        let k = headerKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !k.isEmpty {
            req.setValue(headerValue, forHTTPHeaderField: k)
        }

        let cfg = URLSessionConfiguration.ephemeral
        let session = URLSession(configuration: cfg)
        defer { session.finishTasksAndInvalidate(); isLoading = false }

        do {
            let (data, resp) = try await session.data(for: req)
            latencyMs = max(1, Int(Date().timeIntervalSince(start) * 1000))
            statusCode = (resp as? HTTPURLResponse)?.statusCode ?? 200
            if let obj = try? JSONSerialization.jsonObject(with: data),
               let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
               let str = String(data: pretty, encoding: .utf8) {
                responseBody = str
            } else {
                responseBody = String(data: data, encoding: .utf8) ?? "<binary \(data.count) bytes>"
            }
            ScritaHaptics.light(enabled: store.settings.enableHaptics)
        } catch {
            errorText = error.localizedDescription
        }
    }
}

private struct APICheatSheetSection: View {
    let accent: Color
    let onCopy: (String) -> Void
    @State private var query = ""
    @State private var expandedIds = Set<String>(["listwidget", "lineargradient"])

    private var items: [ScriptableAPIDocItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return ScriptableAPIDocItem.all }
        return ScriptableAPIDocItem.all.filter {
            $0.name.lowercased().contains(q) ||
            $0.signature.lowercased().contains(q) ||
            $0.summary.lowercased().contains(q)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索 Scriptable API", text: $query)
                        .font(.subheadline)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .scritaCardSurface(cornerRadius: 12)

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
                                        .foregroundStyle(.primary)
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
                                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                                Button {
                                    UIPasteboard.general.string = item.example
                                    onCopy("已复制示例")
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "doc.on.doc")
                                        Text("复制示例")
                                    }
                                    .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }
                    .padding(14)
                    .scritaCardSurface(cornerRadius: 16)
                }
            }
            .padding(16)
        }
    }
}
