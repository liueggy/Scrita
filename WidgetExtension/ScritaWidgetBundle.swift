import WidgetKit
import SwiftUI
import ScritaCore

struct ScritaTimelineProvider: AppIntentTimelineProvider {
    typealias Entry = ScritaTimelineEntry
    typealias Intent = ScritaWidgetConfigurationIntent

    private func coreFamily(from systemFamily: WidgetKit.WidgetFamily) -> ScritaCore.WidgetFamily {
        switch systemFamily {
        case .systemSmall: return .small
        case .systemMedium: return .medium
        case .systemLarge: return .large
        case .accessoryCircular: return .accessoryCircular
        case .accessoryRectangular: return .accessoryRectangular
        case .accessoryInline: return .accessoryInline
        default: return .medium
        }
    }

    func placeholder(in context: Context) -> ScritaTimelineEntry {
        let family = coreFamily(from: context.family)
        let desc = WidgetExtensionStore.descriptor(for: nil)
        return ScritaTimelineEntry(
            date: Date(),
            widgetId: desc.id,
            widgetName: desc.name,
            family: family,
            allowNetwork: false,
            widget: RenderedWidget(
                spacing: 6,
                children: [
                    .text(WidgetTextNode(text: desc.name, font: WidgetFontValue(size: 13, weight: "bold", design: "monospaced"))),
                    .text(WidgetTextNode(text: "SCRITA", font: WidgetFontValue(size: 20, weight: "bold", design: "monospaced")))
                ]
            ),
            canvasImages: [:],
            errorMessage: nil
        )
    }

    func snapshot(for configuration: ScritaWidgetConfigurationIntent, in context: Context) async -> ScritaTimelineEntry {
        let family = coreFamily(from: context.family)
        let desc = WidgetExtensionStore.descriptor(for: configuration.widget?.id)
        let outcome = await WidgetExtensionEngine.execute(
            descriptor: desc,
            family: family,
            parameterOverride: configuration.parameterOverride,
            isDark: false,
            allowNetwork: context.isPreview ? false : configuration.allowNetwork
        )
        return ScritaTimelineEntry(
            date: Date(),
            widgetId: desc.id,
            widgetName: desc.name,
            family: family,
            allowNetwork: configuration.allowNetwork,
            widget: outcome.widget,
            canvasImages: outcome.canvasImages,
            errorMessage: outcome.errorMessage
        )
    }

    func timeline(for configuration: ScritaWidgetConfigurationIntent, in context: Context) async -> Timeline<ScritaTimelineEntry> {
        let family = coreFamily(from: context.family)
        let desc = WidgetExtensionStore.descriptor(for: configuration.widget?.id)
        let outcome = await WidgetExtensionEngine.execute(
            descriptor: desc,
            family: family,
            parameterOverride: configuration.parameterOverride,
            isDark: false,
            allowNetwork: configuration.allowNetwork
        )
        let now = Date()
        let entry = ScritaTimelineEntry(
            date: now,
            widgetId: desc.id,
            widgetName: desc.name,
            family: family,
            allowNetwork: configuration.allowNetwork,
            widget: outcome.widget,
            canvasImages: outcome.canvasImages,
            errorMessage: outcome.errorMessage
        )
        let defaultRefresh = now.addingTimeInterval(15 * 60)
        let nextRefresh: Date = {
            if let ts = outcome.widget?.refreshAfterTimestampMs {
                let requested = Date(timeIntervalSince1970: ts / 1000.0)
                let minDate = now.addingTimeInterval(5 * 60)
                let maxDate = now.addingTimeInterval(6 * 60 * 60)
                return min(max(requested, minDate), maxDate)
            }
            return defaultRefresh
        }()
        return Timeline(entries: [entry], policy: .after(nextRefresh))
    }
}

struct ScritaConfigurableWidget: Widget {
    let kind: String = ScritaWidgetConstants.kind

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: ScritaWidgetConfigurationIntent.self,
            provider: ScritaTimelineProvider()
        ) { entry in
            ScritaHomeWidgetView(entry: entry)
        }
        .configurationDisplayName("Scrita 组件")
        .description("在桌面或锁屏直接运行你的 Scrita 组件，支持刷新与点击交互。")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
        .contentMarginsDisabled()
    }
}

@main
struct ScritaWidgetBundle: WidgetBundle {
    var body: some Widget {
        ScritaConfigurableWidget()
    }
}
