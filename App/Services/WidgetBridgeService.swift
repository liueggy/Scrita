import Foundation
import WidgetKit
import ScritaCore

/// Bridges ScritaStore and Studio previews with the ScritaWidget WidgetKit extension.
@MainActor
final class WidgetBridgeService {
    static let shared = WidgetBridgeService()

    private init() {}

    func status() -> SharedWidgetContainer.AppGroupStatus {
        SharedWidgetContainer.resolveAppGroup()
    }

    func syncCatalog(projects: [WidgetProject], allowLiveNetwork: Bool) {
        let groupStatus = SharedWidgetContainer.resolveAppGroup()
        guard let dir = groupStatus.containerURL else { return }

        let descriptors = projects.map { SharedWidgetDescriptor(project: $0, allowLiveNetwork: allowLiveNetwork) }
        let catalog = SharedWidgetCatalog(updatedAt: Date(), widgets: descriptors)
        let storage = SharedWidgetStorage(baseDirectory: dir)
        do {
            try storage.saveCatalog(catalog)
            var keepIds = Set(descriptors.map(\.id))
            for tpl in SharedWidgetDescriptor.builtInFallbackDescriptors() {
                keepIds.insert(tpl.id)
            }
            storage.pruneDeletedWidgets(keeping: keepIds)
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            AppLogger.log(category: .system, level: .warning, title: "桌面组件同步失败", detail: error.localizedDescription)
        }
    }

    func syncSnapshot(project: WidgetProject, family: ScritaCore.WidgetFamily, isDark: Bool, result: RuntimeExecutionResult) {
        guard let widget = result.widget else { return }
        let groupStatus = SharedWidgetContainer.resolveAppGroup()
        guard let dir = groupStatus.containerURL else { return }

        let storage = SharedWidgetStorage(baseDirectory: dir)
        let snapshot = SharedWidgetSnapshot(
            widget: widget,
            canvases: result.canvases,
            family: family,
            isDark: isDark,
            renderedAt: Date()
        )
        do {
            try storage.saveSnapshot(snapshot, widgetId: project.id.uuidString, family: family, isDark: isDark)
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            AppLogger.log(category: .system, level: .warning, title: "桌面快照写入失败", detail: error.localizedDescription)
        }
    }

    func reloadAllWidgets() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}
