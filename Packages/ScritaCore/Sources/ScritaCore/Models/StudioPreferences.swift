import Foundation

/// Defaults for newly opened sessions. No switch can make automatic renders go online.
public struct StudioPreferences: Codable, Equatable, Sendable {
    public var animatedEntrance = true
    public var compactLibrary = false
    public var interactions = true
    public var dialogs = true
    public var shareSummary = true
    public var functionCalling = false
    public var system: Set<SystemCapability> = [.device]

    public init() {}

    // Each field migrates independently. In particular, an empty permission
    // list stays empty and unknown future capabilities never grant access.
    private enum CodingKeys: String, CodingKey {
        case animatedEntrance, compactLibrary, interactions, dialogs, shareSummary, functionCalling, system
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        animatedEntrance = try c.decodeIfPresent(Bool.self, forKey: .animatedEntrance) ?? animatedEntrance
        compactLibrary = try c.decodeIfPresent(Bool.self, forKey: .compactLibrary) ?? compactLibrary
        interactions = try c.decodeIfPresent(Bool.self, forKey: .interactions) ?? interactions
        dialogs = try c.decodeIfPresent(Bool.self, forKey: .dialogs) ?? dialogs
        shareSummary = try c.decodeIfPresent(Bool.self, forKey: .shareSummary) ?? shareSummary
        functionCalling = try c.decodeIfPresent(Bool.self, forKey: .functionCalling) ?? functionCalling
        if let ids = try c.decodeIfPresent([String].self, forKey: .system) {
            system = Set(ids.compactMap(SystemCapability.init(rawValue:)))
        }
    }
}

public enum SystemCapability: String, CaseIterable, Codable, Identifiable, Sendable {
    case device, calendar, reminders, location, clipboard, notification, haptics

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .device: return "设备状态"
        case .calendar: return "日历"
        case .reminders: return "提醒事项"
        case .location: return "大致位置"
        case .clipboard: return "剪贴板"
        case .notification: return "本地通知"
        case .haptics: return "触感反馈"
        }
    }
    public var symbol: String {
        switch self {
        case .device: return "battery.75percent"
        case .calendar: return "calendar"
        case .reminders: return "checklist"
        case .location: return "location"
        case .clipboard: return "doc.on.clipboard"
        case .notification: return "bell"
        case .haptics: return "hand.tap"
        }
    }
    public var detail: String {
        switch self {
        case .device: return "手动预览使用本机电量、充电状态、系统与屏幕信息。"
        case .calendar: return "只读今天、明天或指定一周内的日程，最多 20 条。"
        case .reminders: return "只读未完成或今天到期的提醒，最多 20 条。"
        case .location: return "每次只请求一次位置，坐标保留两位小数。"
        case .clipboard: return "读取或写入文本，每次最多 4,000 字。"
        case .notification: return "每次运行最多安排一条本地通知，可在设置中撤销。"
        case .haptics: return "请系统播放一次轻触反馈，遵循应用触感开关。"
        }
    }
    public var api: String {
        switch self {
        case .device: return "Device.batteryLevel()"
        case .calendar: return "await CalendarEvent.today()"
        case .reminders: return "await Reminder.allIncomplete()"
        case .location: return "await Location.current()"
        case .clipboard: return "Pasteboard.copyString(…) / pasteString()"
        case .notification: return "await notification.schedule()"
        case .haptics: return "HapticFeedback.light()"
        }
    }
}
