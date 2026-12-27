import Foundation
import ScritaCore

// Generate a dependency-free template playground from the same sources as iOS.
let models = WidgetTemplates.allTemplates.map {
    ["name": $0.name, "code": $0.code, "parameter": $0.widgetParameter, "category": $0.category]
}
let cards = [AssistantCard.lockLayout, .previewSettings]
let payload: [String: Any] = [
    "templates": models,
    "bridge": ScriptableBridgeJS.source,
    "cards": try JSONSerialization.jsonObject(with: JSONEncoder().encode(cards))
]
let data = try JSONSerialization.data(withJSONObject: payload, options: .sortedKeys)
let template = try String(contentsOfFile: "Tools/Preview/preview.html", encoding: .utf8)
let json = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "<", with: "\\u003c")
let html = template.replacingOccurrences(of: "SCRITA_PAYLOAD", with: json)
try FileManager.default.createDirectory(atPath: "build/preview", withIntermediateDirectories: true)
try html.write(toFile: "build/preview/index.html", atomically: true, encoding: .utf8)
