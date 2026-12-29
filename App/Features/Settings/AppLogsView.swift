import SwiftUI
import UIKit
import ScritaCore

struct AppLogsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    private let logger = AppLogger.shared
    @State private var selectedCategory: AppLogCategory? = nil
    @State private var errorsOnly = false
    @State private var query = ""
    @State private var expandedIds = Set<UUID>()
    @State private var exportURL: URL?
    @State private var toastMessage: String?

    private var accent: Color { store.accentColor(isDark: colorScheme == .dark) }

    private static let tsFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MM-dd HH:mm:ss"
        return df
    }()

    private var filteredEntries: [AppLogEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return logger.entries.filter { entry in
            if let selectedCategory, entry.category != selectedCategory { return false }
            if errorsOnly && entry.level != .error { return false }
            if !q.isEmpty {
                let hay = (entry.title + " " + (entry.detail ?? "") + " " + entry.category.label).lowercased()
                return hay.contains(q)
            }
            return true
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    chip(title: "全部", active: selectedCategory == nil && !errorsOnly) {
                        selectedCategory = nil
                        errorsOnly = false
                    }
                    chip(title: "仅错误", active: errorsOnly, tint: .red) {
                        errorsOnly.toggle()
                    }
                    ForEach(AppLogCategory.allCases) { cat in
                        chip(title: cat.label, active: selectedCategory == cat) {
                            selectedCategory = (selectedCategory == cat) ? nil : cat
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 6)

            if let toastMessage {
                Text(toastMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
            }

            if filteredEntries.isEmpty {
                ContentUnavailableView(
                    "暂无日志",
                    systemImage: "doc.text.magnifyingglass",
                    description: Text(logger.entries.isEmpty ? "AI 请求、脚本运行和导出记录会自动汇总在这里。" : "当前筛选条件下没有匹配记录。")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filteredEntries) { entry in
                    let isExpanded = expandedIds.contains(entry.id)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 8) {
                            Circle()
                                .fill(levelColor(entry.level))
                                .frame(width: 7, height: 7)
                                .padding(.top, 5)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(entry.category.label)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(levelColor(entry.level))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(levelColor(entry.level).opacity(0.12), in: Capsule())

                                    Text(Self.tsFormatter.string(from: entry.timestamp))
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)

                                    Spacer()

                                    if entry.detail != nil {
                                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.tertiary)
                                    }
                                }

                                Text(entry.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(entry.level == .error ? Color.red : Color.primary)
                                    .textSelection(.enabled)

                                if let detail = entry.detail, !detail.isEmpty, isExpanded {
                                    Text(detail)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                        .textSelection(.enabled)
                                        .padding(8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            }
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard entry.detail != nil else { return }
                        if isExpanded {
                            expandedIds.remove(entry.id)
                        } else {
                            expandedIds.insert(entry.id)
                        }
                    }
                    .contextMenu {
                        Button {
                            let full = "[\(Self.tsFormatter.string(from: entry.timestamp))] [\(entry.category.label)] [\(entry.level.label)] \(entry.title)" + (entry.detail.map { "\n\($0)" } ?? "")
                            UIPasteboard.general.string = full
                            toastMessage = "已复制该条日志"
                        } label: {
                            Label("复制此条", systemImage: "doc.on.doc")
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
        .background(ScritaTheme.canvasBackground(isDark: colorScheme == .dark))
        .navigationTitle("运行与网络日志")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "搜索日志")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    exportURL = logger.exportLogFile(store: store)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("导出日志")

                Menu {
                    Button {
                        UIPasteboard.general.string = logger.formatReport(store: store)
                        toastMessage = "已复制全部日志"
                    } label: {
                        Label("复制全部日志", systemImage: "doc.on.doc")
                    }
                    Button(role: .destructive) {
                        logger.clear()
                        expandedIds.removeAll()
                        toastMessage = "已清空日志"
                    } label: {
                        Label("清空日志", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("更多操作")
            }
        }
        .sheet(item: Binding(
            get: { exportURL.map { ShareFileItem(url: $0) } },
            set: { if $0 == nil { exportURL = nil } }
        )) { item in
            ActivityView(items: [item.url])
        }
    }

    private func chip(title: String, active: Bool, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        let isDark = colorScheme == .dark
        let color = tint ?? ScritaTheme.inkPrimary(isDark: isDark)
        let activeFg = tint != nil ? Color.white : ScritaTheme.inkOnPrimary(isDark: isDark)
        return Button(action: action) {
            Text(title)
                .font(.caption.weight(active ? .semibold : .medium))
                .padding(.horizontal, 12)
                .frame(height: 30)
                .foregroundStyle(active ? activeFg : ScritaTheme.inkPrimary(isDark: isDark))
                .background(active ? color : ScritaTheme.cardBackground(isDark: isDark), in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(active ? Color.clear : ScritaTheme.border(isDark: isDark), lineWidth: 0.75)
                )
        }
        .buttonStyle(.scritaPressable(scale: 0.95))
    }

    private func levelColor(_ level: AppLogLevel) -> Color {
        switch level {
        case .info: return .secondary
        case .network: return .cyan
        case .warning: return .orange
        case .error: return .red
        }
    }
}
