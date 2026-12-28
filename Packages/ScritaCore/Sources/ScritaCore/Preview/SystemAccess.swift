import Foundation

public struct PreviewSystemRequest: Decodable, Equatable, Sendable {
    public enum Operation: String, Decodable, Sendable {
        case calendarToday, calendarTomorrow, calendarBetween, remindersIncomplete, remindersToday
        case location, clipboardRead, clipboardWrite, notification, haptic
    }

    public let operation: Operation
    public let start: Double?
    public let end: Double?
    public let text: String?
    public let title: String?
    public let trigger: Double?

    public var capability: SystemCapability {
        switch operation {
        case .calendarToday, .calendarTomorrow, .calendarBetween: return .calendar
        case .remindersIncomplete, .remindersToday: return .reminders
        case .location: return .location
        case .clipboardRead, .clipboardWrite: return .clipboard
        case .notification: return .notification
        case .haptic: return .haptics
        }
    }

    public var accessTitle: String {
        switch operation {
        case .calendarToday: return "读取今天的日程"
        case .calendarTomorrow: return "读取明天的日程"
        case .calendarBetween: return "读取指定时段的日程"
        case .remindersIncomplete: return "读取未完成的提醒"
        case .remindersToday: return "读取今天到期的提醒"
        case .location: return "读取一次大致位置"
        case .clipboardRead: return "读取剪贴板文字"
        case .clipboardWrite: return "复制到剪贴板"
        case .notification: return "安排一条本地通知"
        case .haptic: return "播放轻触反馈"
        }
    }

    public var readsPrivateData: Bool {
        switch operation {
        case .clipboardWrite, .notification, .haptic: return false
        default: return true
        }
    }

    public static func parse(_ json: String, now: Date = Date()) -> Self? {
        guard json.utf8.count <= 32_768, let r = try? JSONDecoder().decode(Self.self, from: Data(json.utf8)) else { return nil }
        switch r.operation {
        case .calendarBetween:
            guard let start = r.start, let end = r.end, start < end, end - start <= 604_800_000,
                  abs(start / 1000 - now.timeIntervalSince1970) < 366 * 86400 else { return nil }
        case .clipboardWrite:
            guard let text = r.text, !text.isEmpty, text.count <= 4_000 else { return nil }
        case .notification:
            guard let title = r.title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  title.count <= 80, (r.text?.count ?? 0) <= 240 else { return nil }
            if let trigger = r.trigger {
                let delay = trigger / 1000 - now.timeIntervalSince1970
                if delay <= 0 || delay > 30 * 86_400 { return nil }
            }
        default: break
        }
        return r
    }
}

/// One budget per JS evaluation. Check on the native side even if a script
/// bypasses the JS helpers and calls the bridge directly.
public struct PreviewSystemPolicy: Sendable {
    public let allowed: Set<SystemCapability>
    public let interactive: Bool
    public let online: Bool
    private var prompts = 0
    private var requestedNotification = false
    public private(set) var privateRead = false

    public init(allowed: Set<SystemCapability> = [], interactive: Bool = false, online: Bool = false) {
        self.allowed = allowed
        self.interactive = interactive
        self.online = online
    }

    public mutating func check(_ request: PreviewSystemRequest) -> String? {
        guard interactive else { return "请先打开脚本表单，再点应用运行。" }
        guard allowed.contains(request.capability) else {
            return "请在设置的系统接口中启用“" + request.capability.title + "”。"
        }
        if request.readsPrivateData && online { return "读取私人数据前，请关闭本次运行的实时网络。" }
        if privateRead && !request.readsPrivateData { return "读取私人数据后，本次运行不能再触发外部操作。" }
        guard prompts < 6 else { return "本次运行已达到系统请求上限。" }
        if request.operation == .notification {
            guard !requestedNotification else { return "每次运行只允许一次通知请求。" }
            requestedNotification = true
        }
        prompts += 1
        return nil
    }

    public mutating func markDelivered(_ request: PreviewSystemRequest) {
        if request.readsPrivateData { privateRead = true }
    }
}
