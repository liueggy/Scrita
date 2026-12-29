import SwiftUI
import ScritaCore

struct StudioCodePane: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var vm: StudioViewModel
    let accent: Color

    @State private var showSearchBar = false
    @State private var searchQuery = ""
    @State private var replaceText = ""
    @State private var currentMatchIndex = 0
    @State private var showSnapshotAlert = false
    @State private var snapshotNote = ""

    private var isDark: Bool { colorScheme == .dark }

    private var codeBinding: Binding<String> {
        Binding(
            get: { vm.project?.code ?? "" },
            set: { vm.updateCode($0) }
        )
    }

    private var topWarning: ScriptableDiagnostic? {
        vm.diagnostics.first(where: { $0.severity == .error }) ?? vm.diagnostics.first(where: { $0.severity == .warning })
    }

    private var matches: [NSRange] {
        let q = searchQuery
        guard !q.isEmpty, let code = vm.project?.code else { return [] }
        let ns = code as NSString
        var found: [NSRange] = []
        var searchRange = NSRange(location: 0, length: ns.length)
        while searchRange.length > 0 {
            let range = ns.range(of: q, options: [.caseInsensitive], range: searchRange)
            if range.location == NSNotFound { break }
            found.append(range)
            let nextLoc = range.location + max(1, range.length)
            if nextLoc >= ns.length { break }
            searchRange = NSRange(location: nextLoc, length: ns.length - nextLoc)
        }
        return found
    }

    var body: some View {
        VStack(spacing: 6) {
            // Pro IDE Header Bar (uniform 30pt controls)
            HStack(spacing: 6) {
                Button {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.22, bounce: 0.1)) {
                        showSearchBar.toggle()
                    }
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.caption.weight(.semibold))
                        .scritaIconCircle(size: 30, active: showSearchBar, accent: accent)
                }
                .buttonStyle(.scritaPressable)
                .accessibilityLabel("查找替换")

                Menu {
                    ForEach(CodeSnippet.all) { snippet in
                        Button {
                            vm.pendingCodeInsert = "\n" + snippet.code + "\n"
                            ScritaHaptics.light(enabled: store.settings.enableHaptics)
                        } label: {
                            Label(snippet.title, systemImage: snippet.symbolName)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "curlybraces.square")
                            .font(.caption.weight(.semibold))
                        Text("片段")
                            .font(.caption.weight(.medium))
                    }
                    .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                    .padding(.horizontal, 10)
                    .frame(height: 30, alignment: .center)
                    .scritaCardSurface(cornerRadius: 15, elevated: false)
                }
                .buttonStyle(.scritaPressable)

                Button {
                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                    store.settings.autoPreviewOnEdit.toggle()
                    store.persistLocalSettings()
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(store.settings.autoPreviewOnEdit ? ScritaTheme.signalGreen(isDark: isDark) : ScritaTheme.inkTertiary(isDark: isDark))
                            .frame(width: 6, height: 6)
                        Text("实时")
                            .font(.caption.weight(.medium))
                    }
                    .foregroundStyle(store.settings.autoPreviewOnEdit ? ScritaTheme.inkPrimary(isDark: isDark) : ScritaTheme.inkSecondary(isDark: isDark))
                    .padding(.horizontal, 10)
                    .frame(height: 30, alignment: .center)
                    .scritaCardSurface(cornerRadius: 15, elevated: false)
                }
                .buttonStyle(.scritaPressable)

                Button {
                    snapshotNote = ""
                    showSnapshotAlert = true
                } label: {
                    Image(systemName: "bookmark")
                        .font(.caption.weight(.semibold))
                        .scritaIconCircle(size: 30, active: false, accent: accent)
                }
                .buttonStyle(.scritaPressable)
                .accessibilityLabel("保存快照")

                Spacer(minLength: 4)

                Text("\(vm.codeLineCount) 行")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(ScritaTheme.inkSecondary(isDark: isDark))

                Button {
                    vm.inspectorTab = .preflight
                    vm.workspaceTab = .inspector
                } label: {
                    if vm.diagnosticIssueCount > 0 {
                        let color = vm.hasDiagnosticError ? ScritaTheme.signalRed(isDark: isDark) : ScritaTheme.signalAmber(isDark: isDark)
                        HStack(spacing: 4) {
                            Image(systemName: vm.hasDiagnosticError ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                                .font(.caption2)
                            Text("\(vm.diagnosticIssueCount)")
                                .font(.caption2.monospaced().weight(.bold))
                        }
                        .foregroundStyle(color)
                        .padding(.horizontal, 9)
                        .frame(height: 28, alignment: .center)
                        .background(color.opacity(0.14), in: Capsule())
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(ScritaTheme.signalGreen(isDark: isDark))
                            .frame(width: 28, height: 28)
                    }
                }
                .buttonStyle(.scritaPressable)
            }
            .padding(.horizontal, 12)

            if showSearchBar {
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        TextField("查找代码…", text: $searchQuery)
                            .font(.caption.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: searchQuery) { _, _ in
                                currentMatchIndex = 0
                                jumpToCurrentMatch()
                            }
                        if !searchQuery.isEmpty {
                            Text(matches.isEmpty ? "0/0" : "\(min(currentMatchIndex + 1, matches.count))/\(matches.count)")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Button { stepMatch(-1) } label: {
                            Image(systemName: "chevron.up").font(.caption)
                        }
                        .disabled(matches.isEmpty)
                        Button { stepMatch(1) } label: {
                            Image(systemName: "chevron.down").font(.caption)
                        }
                        .disabled(matches.isEmpty)
                    }
                    Divider()
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        TextField("替换为…", text: $replaceText)
                            .font(.caption.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("替换") { replaceCurrent() }
                            .font(.caption2.weight(.semibold))
                            .disabled(matches.isEmpty)
                        Button("全部") { replaceAll() }
                            .font(.caption2.weight(.semibold))
                            .disabled(matches.isEmpty)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .scritaCardSurface(cornerRadius: 14)
                .padding(.horizontal, 12)
                .transition(reduceMotion ? .identity : .move(edge: .top).combined(with: .opacity))
            }

            if let diag = topWarning {
                let color = diag.severity == .error ? ScritaTheme.signalRed(isDark: isDark) : ScritaTheme.signalAmber(isDark: isDark)
                HStack(spacing: 8) {
                    Image(systemName: diag.severity == .error ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(color)
                    Text(diag.line.map { "L\($0) · \(diag.title)" } ?? diag.title)
                        .font(.caption2.weight(.medium))
                        .lineLimit(1)
                    Spacer()
                    if let line = diag.line {
                        Button("跳至 L\(line)") { vm.jumpToCodeLine(line) }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                    }
                    if diag.id == "no-inapp-preview" || diag.id == "drawctx-blurry" || diag.id == "complete-missing" {
                        Button("自动修复") { vm.applyPreflightAutoFix() }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(accent)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(color.opacity(0.11), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.horizontal, 12)
            }

            if vm.project != nil {
                ScritaCodeEditorView(
                    text: codeBinding,
                    fontSize: store.settings.editorFontSize,
                    wordWrap: store.settings.editorWordWrap,
                    highContrast: store.settings.highContrastCode,
                    isDark: isDark,
                    pendingInsert: vm.pendingCodeInsert,
                    undoTrigger: vm.undoTrigger,
                    redoTrigger: vm.redoTrigger,
                    searchTargetRange: vm.searchTargetRange,
                    onInsertHandled: { vm.pendingCodeInsert = nil },
                    onSearchRangeHandled: { vm.searchTargetRange = nil }
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75)
                )
                .shadow(color: .black.opacity(isDark ? 0.22 : 0.03), radius: 6, y: 2)
                .padding(.horizontal, 12)
            }

            // Tactile Keycap & Action Bar
            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        keycapIconButton("arrow.uturn.backward", label: "撤销") {
                            ScritaHaptics.light(enabled: store.settings.enableHaptics)
                            vm.undoTrigger += 1
                        }
                        keycapIconButton("arrow.uturn.forward", label: "重做") {
                            ScritaHaptics.light(enabled: store.settings.enableHaptics)
                            vm.redoTrigger += 1
                        }

                        Divider().frame(height: 16).padding(.horizontal, 2)

                        keycapTextButton("⇥", insert: "  ")
                        ForEach(["{}", "()", "[]", "=>", ";", "\"", "'", "`", ".", "="], id: \.self) { sym in
                            keycapTextButton(sym, insert: sym)
                        }
                    }
                }

                Button {
                    if let live = vm.project { store.updateProject(live) }
                    vm.isStageCollapsed = false
                    ScritaHaptics.light(enabled: store.settings.enableHaptics)
                    Task { await vm.runPreview(mode: .app) }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text("应用运行")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 30, alignment: .center)
                    .background(accent, in: Capsule())
                }
                .buttonStyle(.scritaPressable)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .scritaCardSurface(cornerRadius: 18)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .alert("保存快照", isPresented: $showSnapshotAlert) {
            TextField("版本备注（可选）", text: $snapshotNote)
            Button("取消", role: .cancel) {}
            Button("保存") { vm.saveManualSnapshot(note: snapshotNote) }
        }
    }

    private func keycapIconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                .frame(width: 28, height: 28)
                .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.6)
                )
        }
        .buttonStyle(.scritaPressable(scale: 0.92))
        .accessibilityLabel(label)
    }

    private func keycapTextButton(_ title: String, insert: String) -> some View {
        Button {
            ScritaHaptics.light(enabled: store.settings.enableHaptics)
            vm.pendingCodeInsert = insert
        } label: {
            Text(title)
                .font(.caption.monospaced().weight(.semibold))
                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                .padding(.horizontal, 7)
                .frame(minWidth: 27, minHeight: 28)
                .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.6)
                )
        }
        .buttonStyle(.scritaPressable(scale: 0.92))
    }

    private func stepMatch(_ delta: Int) {
        guard !matches.isEmpty else { return }
        currentMatchIndex = (currentMatchIndex + delta + matches.count) % matches.count
        jumpToCurrentMatch()
    }

    private func jumpToCurrentMatch() {
        guard !matches.isEmpty else { return }
        let idx = max(0, min(currentMatchIndex, matches.count - 1))
        vm.searchTargetRange = matches[idx]
    }

    private func replaceCurrent() {
        guard !matches.isEmpty, let code = vm.project?.code else { return }
        let idx = max(0, min(currentMatchIndex, matches.count - 1))
        let updated = (code as NSString).replacingCharacters(in: matches[idx], with: replaceText)
        vm.updateCode(updated)
    }

    private func replaceAll() {
        guard !searchQuery.isEmpty, let code = vm.project?.code else { return }
        let updated = code.replacingOccurrences(of: searchQuery, with: replaceText, options: [.caseInsensitive])
        vm.updateCode(updated)
        ScritaHaptics.light(enabled: store.settings.enableHaptics)
    }
}
