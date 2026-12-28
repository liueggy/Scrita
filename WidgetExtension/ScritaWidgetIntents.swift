import AppIntents
import WidgetKit
import ScritaCore

enum ScritaWidgetConstants {
    static let kind = "com.liueggy.scrita.ConfigurableWidget"
}

struct ScritaWidgetEntity: AppEntity, Sendable {
    let id: String
    let name: String
    let category: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Scrita 组件"
    static var defaultQuery = ScritaWidgetEntityQuery()

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(category)")
    }
}

struct ScritaWidgetEntityQuery: EntityQuery, Sendable {
    func entities(for identifiers: [String]) async throws -> [ScritaWidgetEntity] {
        let all = WidgetExtensionStore.loadAvailableDescriptors()
        let map = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        return identifiers.compactMap { id in
            guard let item = map[id] else { return nil }
            return ScritaWidgetEntity(id: item.id, name: item.name, category: item.category)
        }
    }

    func suggestedEntities() async throws -> [ScritaWidgetEntity] {
        WidgetExtensionStore.loadAvailableDescriptors().map {
            ScritaWidgetEntity(id: $0.id, name: $0.name, category: $0.category)
        }
    }

    func defaultResult() async -> ScritaWidgetEntity? {
        guard let first = WidgetExtensionStore.loadAvailableDescriptors().first else { return nil }
        return ScritaWidgetEntity(id: first.id, name: first.name, category: first.category)
    }
}

struct ScritaWidgetConfigurationIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "配置 Scrita 组件"
    static var description = IntentDescription("选择要在桌面或锁屏显示的 Scrita 组件。")

    @Parameter(title: "组件")
    var widget: ScritaWidgetEntity?

    @Parameter(title: "允许联网刷新", default: true)
    var allowNetwork: Bool

    @Parameter(title: "自定义参数")
    var parameterOverride: String?

    init() {}
}

struct ScritaWidgetActionIntent: AppIntent {
    static var title: LocalizedStringResource = "执行 Scrita 组件操作"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "组件 ID")
    var widgetId: String

    @Parameter(title: "操作 ID")
    var actionId: String

    @Parameter(title: "是否为开关")
    var isToggle: Bool

    @Parameter(title: "开关目标值")
    var nextIsOn: Bool

    @Parameter(title: "允许联网")
    var allowNetwork: Bool

    @Parameter(title: "尺寸")
    var familyRaw: String

    init() {
        self.widgetId = ""
        self.actionId = ""
        self.isToggle = false
        self.nextIsOn = false
        self.allowNetwork = true
        self.familyRaw = ScritaCore.WidgetFamily.medium.rawValue
    }

    init(
        widgetId: String,
        actionId: String,
        isToggle: Bool = false,
        nextIsOn: Bool = false,
        allowNetwork: Bool = true,
        familyRaw: String
    ) {
        self.widgetId = widgetId
        self.actionId = actionId
        self.isToggle = isToggle
        self.nextIsOn = nextIsOn
        self.allowNetwork = allowNetwork
        self.familyRaw = familyRaw
    }

    func perform() async throws -> some IntentResult {
        let descriptor = WidgetExtensionStore.descriptor(for: widgetId)
        let family = ScritaCore.WidgetFamily(rawValue: familyRaw) ?? descriptor.preferredFamily
        let actionPayload: [String: Any]? = {
            if actionId == "__refresh__" || actionId.isEmpty { return nil }
            var dict: [String: Any] = ["id": actionId]
            if isToggle { dict["isOn"] = nextIsOn }
            return dict
        }()

        // Refresh both light and dark caches silently when an interactive action mutates state.
        _ = await WidgetExtensionEngine.execute(
            descriptor: descriptor,
            family: family,
            widgetAction: actionPayload,
            isDark: false,
            allowNetwork: allowNetwork
        )
        WidgetCenter.shared.reloadTimelines(ofKind: ScritaWidgetConstants.kind)
        return .result()
    }
}
