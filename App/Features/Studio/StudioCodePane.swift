import SwiftUI
import ScritaCore

struct StudioCodePane: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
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
            // Compact code toolbar (uniform 30pt height)
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showSearchBar.toggle() }
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.caption.weight(.semibold))
                        .scritaIconCircle(size: 30, active: showSearchBar, accent: accent)
                }
                .buttonStyle(.plain)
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
                    .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    store.settings.autoPreviewOnEdit.toggle()
                    store.persist()
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(store.settings.autoPreviewOnEdit ? Color.green : Color.secondary.opacity(0.5))
                            .frame(width: 6, height: 6)
                        Text("实时")
                            .font(.caption.weight(.medium))
                    }
                    .foregroundStyle(store.settings.autoPreviewOnEdit ? ScritaTheme.inkPrimary(isDark: isDark) : .secondary)
                    .padding(.horizontal, 10)
                    .frame(height: 30, alignment: .center)
                    .background(ScritaTheme.subtleFill(isDark: isDark), in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    snapshotNote = ""
                    showSnapshotAlert = true
                } label: {
                    Image(systemName: "bookmark.fill")
                        .font(.caption)
                        .scritaIconCircle(size: 30, active: false, accent: accent)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("保存快照")

                Spacer()

                if vm.diagnosticIssueCount > 0 {
                    Button {
                        vm.workspaceTab = .inspector
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: vm.hasDiagnosticError ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                                .font(.caption2)
                            Text("\(vm.diagnosticIssueCount)")
                                .font(.caption2.monospaced().weight(.bold))
                        }
                        .foregroundStyle(vm.hasDiagnosticError ? Color.red : Color.orange)
                        .padding(.horizontal, 9)
                        .frame(height: 30, alignment: .center)
                        .background((vm.hasDiagnosticError ? Color.red : Color.orange).opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)

            if showSearchBar {
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        TextField("查找", text: $searchQuery)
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
                        Button {
                            stepMatch(-1)
                        } label: {
                            Image(systemName: "chevron.up").font(.caption)
                        }
                        .disabled(matches.isEmpty)
                        Button {
                            stepMatch(1)
                        } label: {
                            Image(systemName: "chevron.down").font(.caption)
                        }
                        .disabled(matches.isEmpty)
                    }
                    HStack(spacing: 6) {
                        TextField("替换为", text: $replaceText)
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
                .scritaCardSurface(cornerRadius: 12)
                .padding(.horizontal, 12)
            }

            if let diag = topWarning {
                HStack(spacing: 8) {
                    Image(systemName: diag.severity == .error ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(diag.severity == .error ? Color.red : Color.orange)
                    Text(diag.line.map { "L\($0) · \(diag.title)" } ?? diag.title)
                        .font(.caption2.weight(.medium))
                        .lineLimit(1)
                    Spacer()
                    if diag.id == "no-inapp-preview" {
                        Button("修复") { vm.applyPreflightAutoFix() }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(accent)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background((diag.severity == .error ? Color.red : Color.orange).opacity(0.11), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(.separator), lineWidth: 0.5))
                .padding(.horizontal, 12)
            }

            // Extended symbol & action bar
            ScritaGlassContainer(spacing: 6) {
                HStack(spacing: 6) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            Button { vm.undoTrigger += 1 } label: {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                    .frame(width: 28, height: 30)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("撤销")

                            Button { vm.redoTrigger += 1 } label: {
                                Image(systemName: "arrow.uturn.forward")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                    .frame(width: 28, height: 30)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("重做")

                            Divider().frame(height: 14).padding(.horizontal, 2)

                            Button { vm.pendingCodeInsert = "  " } label: {
                                Text("⇥")
                                    .font(.caption.monospaced().weight(.medium))
                                    .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                    .frame(minWidth: 26, minHeight: 30)
                            }
                            .buttonStyle(.plain)

                            ForEach(["{}", "()", "[]", "=>", ";", "\"", "'", "`", "."], id: \.self) { sym in
                                Button { vm.pendingCodeInsert = sym } label: {
                                    Text(sym)
                                        .font(.caption.monospaced().weight(.medium))
                                        .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                                        .frame(minWidth: 24, minHeight: 30)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Button {
                        if let live = vm.project { store.updateProject(live) }
                        vm.isStageCollapsed = false
                        Task { await vm.runPreview(mode: .app) }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "play.fill")
                                .font(.caption2)
                            Text("应用运行")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 30, alignment: .center)
                        .background(accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .scritaControlCapsule(interactive: true)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
        }
        .alert("保存快照", isPresented: $showSnapshotAlert) {
            TextField("版本备注（可选）", text: $snapshotNote)
            Button("取消", role: .cancel) {}
            Button("保存") { vm.saveManualSnapshot(note: snapshotNote) }
        }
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
