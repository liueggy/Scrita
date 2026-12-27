import Foundation

public struct WidgetColorValue: Codable, Equatable, Sendable {
    public var lightHex: String
    public var darkHex: String
    public var alpha: Double

    public init(lightHex: String, darkHex: String? = nil, alpha: Double = 1.0) {
        self.lightHex = lightHex
        self.darkHex = darkHex ?? lightHex
        self.alpha = alpha
    }

    public func hex(isDark: Bool) -> String {
        isDark ? darkHex : lightHex
    }
}

public struct WidgetGradientValue: Codable, Equatable, Sendable {
    public var colors: [WidgetColorValue]
    public var locations: [Double]
    public var startPoint: WidgetPointValue
    public var endPoint: WidgetPointValue

    public init(
        colors: [WidgetColorValue],
        locations: [Double] = [],
        startPoint: WidgetPointValue = WidgetPointValue(x: 0, y: 0),
        endPoint: WidgetPointValue = WidgetPointValue(x: 0, y: 1)
    ) {
        self.colors = colors
        self.locations = locations
        self.startPoint = startPoint
        self.endPoint = endPoint
    }
}

public struct WidgetPointValue: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct WidgetSizeValue: Codable, Equatable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}

public struct WidgetRectValue: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct WidgetEdgeInsets: Codable, Equatable, Sendable {
    public var top: Double
    public var leading: Double
    public var bottom: Double
    public var trailing: Double

    public init(top: Double = 14, leading: Double = 14, bottom: Double = 14, trailing: Double = 14) {
        self.top = top
        self.leading = leading
        self.bottom = bottom
        self.trailing = trailing
    }
}

public struct WidgetFontValue: Codable, Equatable, Sendable {
    public var size: Double
    public var weight: String
    public var design: String
    public var isItalic: Bool

    public init(size: Double = 14, weight: String = "regular", design: String = "default", isItalic: Bool = false) {
        self.size = size
        self.weight = weight
        self.design = design
        self.isItalic = isItalic
    }
}

public struct WidgetBorderValue: Codable, Equatable, Sendable {
    public var color: WidgetColorValue
    public var width: Double

    public init(color: WidgetColorValue, width: Double) {
        self.color = color
        self.width = width
    }
}

public struct WidgetTextNode: Codable, Equatable, Sendable {
    public var url: String?
    public var text: String
    public var font: WidgetFontValue
    public var textColor: WidgetColorValue?
    public var textOpacity: Double
    public var lineLimit: Int?
    public var minimumScaleFactor: Double
    public var alignment: String
    public var shadowColor: WidgetColorValue?
    public var shadowRadius: Double
    public var shadowOffset: WidgetPointValue

    public init(
        text: String,
        font: WidgetFontValue = WidgetFontValue(),
        textColor: WidgetColorValue? = nil,
        textOpacity: Double = 1.0,
        lineLimit: Int? = nil,
        minimumScaleFactor: Double = 1.0,
        alignment: String = "leading",
        shadowColor: WidgetColorValue? = nil,
        shadowRadius: Double = 0,
        shadowOffset: WidgetPointValue = WidgetPointValue(x: 0, y: 0)
    ) {
        self.text = text
        self.font = font
        self.textColor = textColor
        self.textOpacity = textOpacity
        self.lineLimit = lineLimit
        self.minimumScaleFactor = minimumScaleFactor
        self.alignment = alignment
        self.shadowColor = shadowColor
        self.shadowRadius = shadowRadius
        self.shadowOffset = shadowOffset
    }
}

public struct WidgetDateNode: Codable, Equatable, Sendable {
    public var url: String?
    public var timestampMs: Double
    public var style: String
    public var font: WidgetFontValue
    public var textColor: WidgetColorValue?
    public var textOpacity: Double
    public var alignment: String

    public init(
        timestampMs: Double,
        style: String = "date",
        font: WidgetFontValue = WidgetFontValue(),
        textColor: WidgetColorValue? = nil,
        textOpacity: Double = 1.0,
        alignment: String = "leading"
    ) {
        self.timestampMs = timestampMs
        self.style = style
        self.font = font
        self.textColor = textColor
        self.textOpacity = textOpacity
        self.alignment = alignment
    }
}

public struct WidgetImageNode: Codable, Equatable, Sendable {
    public var url: String?
    public var canvasId: String?
    public var sfSymbolName: String?
    public var sfSymbolSize: Double?
    public var remoteDataBase64: String?
    public var imageSize: WidgetSizeValue?
    public var cornerRadius: Double
    public var contentMode: String
    public var tintColor: WidgetColorValue?
    public var opacity: Double
    public var alignment: String
    public var resizable: Bool

    public init(
        canvasId: String? = nil,
        sfSymbolName: String? = nil,
        sfSymbolSize: Double? = nil,
        remoteDataBase64: String? = nil,
        imageSize: WidgetSizeValue? = nil,
        cornerRadius: Double = 0,
        contentMode: String = "fit",
        tintColor: WidgetColorValue? = nil,
        opacity: Double = 1.0,
        alignment: String = "leading",
        resizable: Bool = true
    ) {
        self.canvasId = canvasId
        self.sfSymbolName = sfSymbolName
        self.sfSymbolSize = sfSymbolSize
        self.remoteDataBase64 = remoteDataBase64
        self.imageSize = imageSize
        self.cornerRadius = cornerRadius
        self.contentMode = contentMode
        self.tintColor = tintColor
        self.opacity = opacity
        self.alignment = alignment
        self.resizable = resizable
    }
}

public struct WidgetSpacerNode: Codable, Equatable, Sendable {
    public var length: Double?

    public init(length: Double? = nil) {
        self.length = length
    }
}

public struct WidgetStackNode: Codable, Equatable, Sendable {
    public var layout: String
    public var alignment: String
    public var spacing: Double
    public var padding: WidgetEdgeInsets?
    public var size: WidgetSizeValue?
    public var cornerRadius: Double
    public var backgroundColor: WidgetColorValue?
    public var backgroundGradient: WidgetGradientValue?
    public var backgroundImage: WidgetImageNode?
    public var border: WidgetBorderValue?
    public var url: String?
    public var actionId: String?
    public var actionTitle: String?
    public var children: [WidgetElement]

    public init(
        layout: String = "horizontal",
        alignment: String = "center",
        spacing: Double = 0,
        padding: WidgetEdgeInsets? = nil,
        size: WidgetSizeValue? = nil,
        cornerRadius: Double = 0,
        backgroundColor: WidgetColorValue? = nil,
        backgroundGradient: WidgetGradientValue? = nil,
        backgroundImage: WidgetImageNode? = nil,
        border: WidgetBorderValue? = nil,
        url: String? = nil,
        actionId: String? = nil,
        actionTitle: String? = nil,
        children: [WidgetElement] = []
    ) {
        self.layout = layout
        self.alignment = alignment
        self.spacing = spacing
        self.padding = padding
        self.size = size
        self.cornerRadius = cornerRadius
        self.backgroundColor = backgroundColor
        self.backgroundGradient = backgroundGradient
        self.backgroundImage = backgroundImage
        self.border = border
        self.url = url
        self.actionId = actionId
        self.actionTitle = actionTitle
        self.children = children
    }

    private enum CodingKeys: String, CodingKey {
        case layout, alignment, spacing, padding, size, cornerRadius, backgroundColor, backgroundGradient, backgroundImage, border, url, actionId, actionTitle, children
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.layout = try c.decodeIfPresent(String.self, forKey: .layout) ?? "horizontal"
        self.alignment = try c.decodeIfPresent(String.self, forKey: .alignment) ?? "center"
        self.spacing = try c.decodeIfPresent(Double.self, forKey: .spacing) ?? 0
        self.padding = try c.decodeIfPresent(WidgetEdgeInsets.self, forKey: .padding)
        self.size = try c.decodeIfPresent(WidgetSizeValue.self, forKey: .size)
        self.cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? 0
        self.backgroundColor = try c.decodeIfPresent(WidgetColorValue.self, forKey: .backgroundColor)
        self.backgroundGradient = try c.decodeIfPresent(WidgetGradientValue.self, forKey: .backgroundGradient)
        self.backgroundImage = try c.decodeIfPresent(WidgetImageNode.self, forKey: .backgroundImage)
        self.border = try c.decodeIfPresent(WidgetBorderValue.self, forKey: .border)
        self.url = try c.decodeIfPresent(String.self, forKey: .url)
        self.actionId = try c.decodeIfPresent(String.self, forKey: .actionId)
        self.actionTitle = try c.decodeIfPresent(String.self, forKey: .actionTitle)
        self.children = try c.decodeIfPresent([WidgetElement].self, forKey: .children) ?? []
    }
}

public struct WidgetControlNode: Codable, Equatable, Sendable {
    public var kind: String // "button", "toggle", "refresh"
    public var title: String
    public var actionId: String?
    public var isOn: Bool?

    public init(kind: String, title: String, actionId: String? = nil, isOn: Bool? = nil) {
        self.kind = kind
        self.title = title
        self.actionId = actionId
        self.isOn = isOn
    }
}

public struct WidgetProgressNode: Codable, Equatable, Sendable {
    public var value: Double // 0...100
    public var style: String // "circular", "linear"
    public var progressColor: WidgetColorValue?
    public var trackColor: WidgetColorValue?
    public var thickness: Double?
    public var size: WidgetSizeValue?
    public var children: [WidgetElement]

    public init(
        value: Double,
        style: String = "circular",
        progressColor: WidgetColorValue? = nil,
        trackColor: WidgetColorValue? = nil,
        thickness: Double? = nil,
        size: WidgetSizeValue? = nil,
        children: [WidgetElement] = []
    ) {
        self.value = value
        self.style = style
        self.progressColor = progressColor
        self.trackColor = trackColor
        self.thickness = thickness
        self.size = size
        self.children = children
    }

    private enum CodingKeys: String, CodingKey {
        case value, style, progressColor, trackColor, thickness, size, children
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.value = try c.decodeIfPresent(Double.self, forKey: .value) ?? 0
        self.style = try c.decodeIfPresent(String.self, forKey: .style) ?? "circular"
        self.progressColor = try c.decodeIfPresent(WidgetColorValue.self, forKey: .progressColor)
        self.trackColor = try c.decodeIfPresent(WidgetColorValue.self, forKey: .trackColor)
        self.thickness = try c.decodeIfPresent(Double.self, forKey: .thickness)
        self.size = try c.decodeIfPresent(WidgetSizeValue.self, forKey: .size)
        self.children = try c.decodeIfPresent([WidgetElement].self, forKey: .children) ?? []
    }
}

public enum WidgetElement: Codable, Equatable, Sendable {
    case text(WidgetTextNode)
    case date(WidgetDateNode)
    case image(WidgetImageNode)
    case spacer(WidgetSpacerNode)
    case stack(WidgetStackNode)
    case control(WidgetControlNode)
    case progress(WidgetProgressNode)

    private enum CodingKeys: String, CodingKey {
        case type
        case payload
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "text":
            self = .text(try container.decode(WidgetTextNode.self, forKey: .payload))
        case "date":
            self = .date(try container.decode(WidgetDateNode.self, forKey: .payload))
        case "image":
            self = .image(try container.decode(WidgetImageNode.self, forKey: .payload))
        case "spacer":
            self = .spacer(try container.decode(WidgetSpacerNode.self, forKey: .payload))
        case "stack":
            self = .stack(try container.decode(WidgetStackNode.self, forKey: .payload))
        case "control":
            self = .control(try container.decode(WidgetControlNode.self, forKey: .payload))
        case "progress":
            self = .progress(try container.decode(WidgetProgressNode.self, forKey: .payload))
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: container, debugDescription: "Unknown WidgetElement type: \(type)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .text(let value):
            try container.encode("text", forKey: .type)
            try container.encode(value, forKey: .payload)
        case .date(let value):
            try container.encode("date", forKey: .type)
            try container.encode(value, forKey: .payload)
        case .image(let value):
            try container.encode("image", forKey: .type)
            try container.encode(value, forKey: .payload)
        case .spacer(let value):
            try container.encode("spacer", forKey: .type)
            try container.encode(value, forKey: .payload)
        case .stack(let value):
            try container.encode("stack", forKey: .type)
            try container.encode(value, forKey: .payload)
        case .control(let value):
            try container.encode("control", forKey: .type)
            try container.encode(value, forKey: .payload)
        case .progress(let value):
            try container.encode("progress", forKey: .type)
            try container.encode(value, forKey: .payload)
        }
    }
}

public struct RenderedWidget: Codable, Equatable, Sendable {
    public var backgroundColor: WidgetColorValue?
    public var backgroundGradient: WidgetGradientValue?
    public var backgroundImage: WidgetImageNode?
    public var padding: WidgetEdgeInsets
    public var spacing: Double
    public var url: String?
    public var refreshAfterTimestampMs: Double?
    public var addAccessoryWidgetBackground: Bool
    public var children: [WidgetElement]

    public var nodeCount: Int {
        func count(_ els: [WidgetElement]) -> Int {
            els.reduce(0) { acc, el in
                switch el {
                case .stack(let st): return acc + 1 + count(st.children)
                case .progress(let pr): return acc + 1 + count(pr.children)
                default: return acc + 1
                }
            }
        }
        return count(children)
    }

    public init(
        backgroundColor: WidgetColorValue? = nil,
        backgroundGradient: WidgetGradientValue? = nil,
        backgroundImage: WidgetImageNode? = nil,
        padding: WidgetEdgeInsets = WidgetEdgeInsets(),
        spacing: Double = 0,
        url: String? = nil,
        refreshAfterTimestampMs: Double? = nil,
        addAccessoryWidgetBackground: Bool = false,
        children: [WidgetElement] = []
    ) {
        self.backgroundColor = backgroundColor
        self.backgroundGradient = backgroundGradient
        self.backgroundImage = backgroundImage
        self.padding = padding
        self.spacing = spacing
        self.url = url
        self.refreshAfterTimestampMs = refreshAfterTimestampMs
        self.addAccessoryWidgetBackground = addAccessoryWidgetBackground
        self.children = children
    }

    private enum CodingKeys: String, CodingKey {
        case backgroundColor, backgroundGradient, backgroundImage, padding, spacing, url, refreshAfterTimestampMs, addAccessoryWidgetBackground, children
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.backgroundColor = try c.decodeIfPresent(WidgetColorValue.self, forKey: .backgroundColor)
        self.backgroundGradient = try c.decodeIfPresent(WidgetGradientValue.self, forKey: .backgroundGradient)
        self.backgroundImage = try c.decodeIfPresent(WidgetImageNode.self, forKey: .backgroundImage)
        self.padding = try c.decodeIfPresent(WidgetEdgeInsets.self, forKey: .padding) ?? WidgetEdgeInsets()
        self.spacing = try c.decodeIfPresent(Double.self, forKey: .spacing) ?? 0
        self.url = try c.decodeIfPresent(String.self, forKey: .url)
        self.refreshAfterTimestampMs = try c.decodeIfPresent(Double.self, forKey: .refreshAfterTimestampMs)
        self.addAccessoryWidgetBackground = try c.decodeIfPresent(Bool.self, forKey: .addAccessoryWidgetBackground) ?? false
        self.children = try c.decodeIfPresent([WidgetElement].self, forKey: .children) ?? []
    }
}

public struct DrawPathPoint: Codable, Equatable, Sendable {
    public var op: String // "move", "line", "close"
    public var x: Double
    public var y: Double

    public init(op: String, x: Double = 0, y: Double = 0) {
        self.op = op
        self.x = x
        self.y = y
    }
}

public struct DrawCommand: Codable, Equatable, Sendable {
    public var op: String
    public var color: WidgetColorValue?
    public var rect: WidgetRectValue?
    public var lineWidth: Double?
    public var lineCap: String?
    public var cornerWidth: Double?
    public var text: String?
    public var font: WidgetFontValue?
    public var point: WidgetPointValue?
    public var points: [DrawPathPoint]?
    public var alignment: String?
    public var sfSymbolName: String?
    public var canvasId: String?
    public var remoteDataBase64: String?

    public init(
        op: String,
        color: WidgetColorValue? = nil,
        rect: WidgetRectValue? = nil,
        lineWidth: Double? = nil,
        lineCap: String? = nil,
        cornerWidth: Double? = nil,
        text: String? = nil,
        font: WidgetFontValue? = nil,
        point: WidgetPointValue? = nil,
        points: [DrawPathPoint]? = nil,
        alignment: String? = nil,
        sfSymbolName: String? = nil,
        canvasId: String? = nil,
        remoteDataBase64: String? = nil
    ) {
        self.op = op
        self.color = color
        self.rect = rect
        self.lineWidth = lineWidth
        self.lineCap = lineCap
        self.cornerWidth = cornerWidth
        self.text = text
        self.font = font
        self.point = point
        self.points = points
        self.alignment = alignment
        self.sfSymbolName = sfSymbolName
        self.canvasId = canvasId
        self.remoteDataBase64 = remoteDataBase64
    }
}

public struct DrawCanvasPayload: Codable, Equatable, Sendable {
    public var id: String
    public var width: Double
    public var height: Double
    public var opaque: Bool
    public var commands: [DrawCommand]

    public init(id: String, width: Double, height: Double, opaque: Bool = false, commands: [DrawCommand] = []) {
        self.id = id
        self.width = width
        self.height = height
        self.opaque = opaque
        self.commands = commands
    }
}

public enum RuntimeLogLevel: String, Codable, Sendable, CaseIterable {
    case log
    case warn
    case net
    case error

    public var label: String {
        switch self {
        case .log: return "日志"
        case .warn: return "警告"
        case .net: return "网络"
        case .error: return "错误"
        }
    }
}

public struct RuntimeLogEntry: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var level: RuntimeLogLevel
    public var timestamp: String
    public var message: String

    public init(id: UUID = UUID(), level: RuntimeLogLevel, timestamp: String, message: String) {
        self.id = id
        self.level = level
        self.timestamp = timestamp
        self.message = message
    }
}

public struct RuntimeExecutionResult: Codable, Equatable, Sendable {
    public var widget: RenderedWidget?
    public var canvases: [String: DrawCanvasPayload]
    public var logs: [RuntimeLogEntry]
    public var errorMessage: String?
    public var errorLine: Int?
    public var durationMs: Int

    public init(
        widget: RenderedWidget? = nil,
        canvases: [String: DrawCanvasPayload] = [:],
        logs: [RuntimeLogEntry] = [],
        errorMessage: String? = nil,
        errorLine: Int? = nil,
        durationMs: Int = 0
    ) {
        self.widget = widget
        self.canvases = canvases
        self.logs = logs
        self.errorMessage = errorMessage
        self.errorLine = errorLine
        self.durationMs = durationMs
    }
}
