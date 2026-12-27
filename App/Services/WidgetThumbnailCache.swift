import Foundation
import Observation
import SwiftUI
import UIKit
import ScritaCore

@MainActor
@Observable
final class WidgetThumbnailCache {
    static let shared = WidgetThumbnailCache()

    private var outputs: [String: ExecutedWidgetOutput] = [:]
    private var inFlight = Set<String>()

    private func cacheKey(for project: WidgetProject, family: WidgetFamily, isDark: Bool) -> String {
        "\(project.id.uuidString)-\(Int(project.updatedAt.timeIntervalSince1970))-\(project.code.hashValue)-\(family.rawValue)-\(isDark)"
    }

    func output(for project: WidgetProject, family: WidgetFamily, isDark: Bool) -> ExecutedWidgetOutput? {
        outputs[cacheKey(for: project, family: family, isDark: isDark)]
    }

    func ensureRendered(project: WidgetProject, family: WidgetFamily, isDark: Bool) async {
        let key = cacheKey(for: project, family: family, isDark: isDark)
        if outputs[key] != nil || inFlight.contains(key) { return }
        inFlight.insert(key)
        defer { inFlight.remove(key) }

        let result = await ScriptableRuntimeEngine.shared.execute(
            code: project.code,
            scriptName: "thumb_\(project.id.uuidString.prefix(8))",
            family: family,
            parameter: project.widgetParameter,
            queryParameters: [:],
            isDark: isDark,
            allowLiveNetwork: false,
            timeoutSeconds: 4
        )
        outputs[key] = result
    }

    func clear() {
        outputs.removeAll()
        inFlight.removeAll()
    }

    func renderPosterPNG(
        output: ExecutedWidgetOutput,
        projectName: String,
        family: WidgetFamily,
        wallpaper: WidgetWallpaper,
        isDark: Bool
    ) -> URL? {
        let poster = ZStack {
            ScriptableStageView.wallpaperView(for: wallpaper)
            VStack(spacing: 14) {
                if let widget = output.result.widget {
                    let card = RenderedWidgetCard(
                        widget: widget,
                        canvasImages: output.canvasImages,
                        family: family,
                        finish: .standard,
                        isDark: isDark,
                        accessoryInk: ScriptableStageView.ink(for: wallpaper)
                    )
                    if family.isLockScreen {
                        LockScreenComposition(family: family, wallpaper: wallpaper, date: Date(), expanded: false) {
                            card
                        }
                        .frame(height: 180)
                    } else {
                        card.scaleEffect(family == .large ? 0.85 : 1.0)
                    }
                }
                HStack(spacing: 6) {
                    Text(projectName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ScriptableStageView.isLightBackdrop(wallpaper) ? Color.white : Color.white.opacity(0.94))
                    Text("· \(family.displayName)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.70))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    ScriptableStageView.isLightBackdrop(wallpaper) ? Color(hex: "#181817").opacity(0.86) : Color.white.opacity(0.14),
                    in: Capsule()
                )
            }
            .padding(32)
        }
        .frame(width: 420, height: family == .large ? 440 : (family.isLockScreen ? 310 : 280))

        let renderer = ImageRenderer(content: poster)
        renderer.scale = 3.0
        guard let uiImage = renderer.uiImage, let pngData = uiImage.pngData() else { return nil }
        let safeName = projectName.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName)-poster.png")
        do {
            try pngData.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
