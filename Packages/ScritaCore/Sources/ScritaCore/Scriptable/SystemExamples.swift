import Foundation

extension SystemCapability {
    /// Small Scriptable programs, shared by the settings gallery and bridge tests.
    public var example: String {
        let operation: String
        switch self {
        case .device:
            operation = #"""
            const level = Device.batteryLevel()
            value = (level < 0 ? "电量不可用" : Math.round(level * 100) + "%") + " · " + Device.systemName() + " " + Device.systemVersion()
            if (config.scritaDeviceLive === false) value += " · 示例"
            """#
        case .calendar:
            operation = #"""
            const events = await CalendarEvent.today()
            value = events.length + " 项日程"
            """#
        case .reminders:
            operation = #"""
            const tasks = await Reminder.allIncomplete()
            value = tasks.length + " 项待办"
            """#
        case .location:
            operation = #"""
            const position = await Location.current()
            value = position.latitude.toFixed(2) + "°, " + position.longitude.toFixed(2) + "°"
            """#
        case .clipboard:
            operation = #"""
            Pasteboard.copyString("来自 Scrita 的一段文字")
            value = "已复制文字"
            """#
        case .notification:
            operation = #"""
            const n = new Notification()
            n.title = "休息片刻"
            n.body = "起来走动一下吧。"
            n.setTriggerDate(new Date(Date.now() + 60 * 1000))
            await n.schedule()
            value = "已安排，1 分钟后提醒"
            """#
        case .haptics:
            operation = #"""
            if (typeof HapticFeedback === "undefined") throw Error("当前环境不支持触感")
            HapticFeedback.light()
            value = "已请求轻触反馈"
            """#
        }

        let action = self == .device ? operation : """
        if (config.runsInApp) {
          \(operation.replacingOccurrences(of: "\n", with: "\n  "))
        }
        """
        return """
        const w = new ListWidget()
        const name = "\(title)"
        let value = "点应用运行"
        \(action)
        w.setPadding(12, 14, 12, 14)
        const heading = w.addText(name)
        heading.font = Font.mediumSystemFont(13)
        heading.textColor = new Color("#D71921")
        w.addSpacer(8)
        const body = w.addText(value)
        body.font = Font.boldSystemFont(19)
        body.minimumScaleFactor = 0.6
        w.url = "scriptable:///run/" + encodeURIComponent(Script.name())
        Script.setWidget(w)
        Script.complete()
        """
    }
}
