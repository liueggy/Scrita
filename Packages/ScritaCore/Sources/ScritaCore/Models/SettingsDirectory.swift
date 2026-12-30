import Foundation

/// Every destination appears once on the home screen. Search points back to
/// these same pages and switches. It never indexes account or project data.
public enum SettingsPage: String, CaseIterable, Identifiable, Sendable {
    case voice = "语音输入"
    case runtime = "运行与联网"
    case tools = "AI 工具"
    case system = "系统接口"
    case account = "ChatGPT"
    case providers = "AI 服务商"
    case generation = "生成与提示词"
    case knowledge = "Skills 与知识库"
    case appearance = "外观与操作"
    case editor = "代码编辑器"
    case homeWidget = "桌面组件"
    case export = "Scriptable 导出"
    case storage = "备份与缓存"
    case diagnostics = "运行与网络日志"
    case switches = "全部开关"

    public enum Group: String, CaseIterable, Sendable {
        case shortcuts = "常用功能"
        case models = "账户与模型"
        case workspace = "界面与组件"
        case data = "数据与诊断"
    }

    public var id: String { rawValue }

    public var group: Group {
        switch self {
        case .voice, .runtime, .tools, .system, .switches: return .shortcuts
        case .account, .providers, .generation, .knowledge: return .models
        case .appearance, .editor, .homeWidget, .export: return .workspace
        case .storage, .diagnostics: return .data
        }
    }

    public static func entries(in group: Group) -> [SettingsPage] {
        allCases.filter { $0.group == group && $0 != .switches }
    }

    fileprivate var terms: String {
        switch self {
        case .voice: return "长按 按住 说话 麦克风 录音 听写 离线模型 下载 简体 繁体 简繁 语音识别 麦克风权限 语音设置 离线模型下载 模型下载 TinyASR ASR mic voice 語音 聽寫 麥克風 長按"
        case .runtime: return "编辑器与预览 实时网络 脚本请求 超时 默认尺寸 新建组件尺寸 锁屏尺寸 离线预览 请求与等待 network"
        case .tools: return "模型工具 对话权限 隐私 函数调用 函数工具 检查摘要 日志 tools"
        case .system: return "权限 系统权限 授权 系统设置 试运行 示例 通知 剪贴板 位置 定位 日历 电量 设备 提醒 触感 日程 权限管理"
        case .account: return "登录 登陆 认证 账号 账户 OpenAI GPT 用量 套餐 订阅 授权 注销 退出 login"
        case .providers: return "API Key 密钥 模型 模型管理 服务商 自定义模型 选择模型 切换模型 地址 测试 拉取 添加模型 DeepSeek OpenAI 代理"
        case .generation: return "温度 temperature 推理 思考程度 系统提示词 prompt"
        case .knowledge: return "技能 RAG 本地文档 规范 提示词 资料 参考"
        case .appearance: return "外观与主题 主题色 配色 颜色 浅色 深色 暗黑 夜间 跟随系统 图标 AppIcon 珍珠 晨曦 暮色 潮汐 布局 theme appearance dark"
        case .editor: return "编辑器与预览 字号 字体 代码编辑"
        case .homeWidget: return "锁屏 小组件 WidgetKit App Group 证书 同步 刷新"
        case .export: return "跳转 文件名 复制 分享 脚本"
        case .storage: return "空间 数据 导入 清除 清理 恢复 迁移 JSON backup"
        case .diagnostics: return "网络请求 报错 错误 诊断 调试 debug logs"
        case .switches: return "功能开关 偏好 常用开关 功能管理"
        }
    }
}

/// Boolean preferences have one binding shared by their page, the switch list
/// and search results. Session overrides and system permissions stay separate.
public enum SettingsSwitch: String, CaseIterable, Identifiable, Sendable {
    case hold = "长按输入框说话"
    case network = "允许手动预览联网"
    case autoPreview = "编辑时自动离线预览"
    case interactions = "组件点击与开关"
    case dialogs = "脚本表单与网页"
    case summary = "共享检查摘要"
    case functions = "启用模型函数调用"
    case logs = "修复时附带日志"
    case saver = "省 Token 模式"
    case reasoning = "默认展开思考过程"
    case stream = "流式输出"
    case motion = "进入动画"
    case compact = "组件页使用紧凑列表"
    case haptics = "触感反馈"
    case wrap = "自动换行"
    case contrast = "高对比代码"
    case snapshot = "自动快照"

    public var id: String { rawValue }
    public var page: SettingsPage {
        switch self {
        case .hold: return .voice
        case .network, .autoPreview, .interactions, .dialogs: return .runtime
        case .summary, .functions, .logs: return .tools
        case .saver, .reasoning, .stream: return .generation
        case .motion, .compact, .haptics: return .appearance
        case .wrap, .contrast, .snapshot: return .editor
        }
    }

    public var isSessionDefault: Bool {
        switch self {
        case .summary, .functions, .interactions, .dialogs: return true
        default: return false
        }
    }

    public var keyPath: WritableKeyPath<AppSettings, Bool>? {
        switch self {
        case .hold: return nil // Device-only. Never export microphone preferences.
        case .network: return \.allowLiveNetwork
        case .autoPreview: return \.autoPreviewOnEdit
        case .interactions: return \.studio.interactions
        case .dialogs: return \.studio.dialogs
        case .summary: return \.studio.shareSummary
        case .functions: return \.studio.functionCalling
        case .logs: return \.autoAttachLogsOnFix
        case .saver: return \.tokenSaverMode
        case .reasoning: return \.autoExpandReasoning
        case .stream: return \.streamSSE
        case .motion: return \.studio.animatedEntrance
        case .compact: return \.studio.compactLibrary
        case .haptics: return \.enableHaptics
        case .wrap: return \.editorWordWrap
        case .contrast: return \.highContrastCode
        case .snapshot: return \.autoSnapshot
        }
    }

    fileprivate var terms: String {
        switch self {
        case .hold: return "语音输入 听写 录音 手势 按住 voice 长按说话"
        case .network: return "联网 网络 实时网络 手动联网 网络权限 network"
        case .autoPreview: return "自动预览 实时预览 预览刷新"
        case .interactions: return "交互 点击操作"
        case .dialogs: return "网页弹窗 对话框 WebView"
        case .summary: return "检查结果 AI 摘要共享 隐私"
        case .functions: return "AI 工具 工具调用 function calling tools"
        case .logs: return "错误报告 故障 日志共享"
        case .saver: return "节省 省钱 上下文"
        case .reasoning: return "推理 展开思考"
        case .stream: return "SSE stream 流式回复"
        case .motion: return "动效 过渡 减弱动态效果 动画效果"
        case .compact: return "排布 组件布局 卡片 密度 列表模式"
        case .haptics: return "震动 振动 触觉 haptic"
        case .wrap: return "代码折行"
        case .contrast: return "高对比度"
        case .snapshot: return "版本历史 备份"
        }
    }
}

public struct SettingsSearch: Sendable {
    public let isActive: Bool
    public let pages: [SettingsPage]
    public let switches: [SettingsSwitch]
    public let capability: SystemCapability?

    public init(_ query: String) {
        let tokens = Self.fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
        isActive = !tokens.isEmpty
        guard !tokens.isEmpty else {
            pages = []
            switches = []
            capability = nil
            return
        }

        func matches(_ value: String) -> Bool {
            let text = Self.fold(value)
            let joined = text.filter { !$0.isWhitespace }
            return tokens.allSatisfy { text.contains($0) || joined.contains($0) }
        }
        let hits = SettingsSwitch.allCases.filter { matches($0.rawValue + " " + $0.terms) }
        switches = hits
        let system = SystemCapability.allCases.first {
            matches($0.title + " " + $0.id + " " + $0.api + " " + Self.terms(for: $0))
        }
        capability = system
        let direct = SettingsPage.allCases.filter { matches($0.rawValue + " " + $0.terms) }
        // A whole keyword wins over a substring. "模型" should put service
        // providers above downloading the voice model, and "锁屏" above size.
        let phrase = tokens.joined()
        let exact = direct.filter { page in
            Self.fold(page.rawValue).filter { !$0.isWhitespace } == phrase ||
                Self.fold(page.terms).split(whereSeparator: \.isWhitespace).contains(Substring(phrase))
        }
        var list = exact + direct.filter { !exact.contains($0) }
        if system != nil && !list.contains(.system) { list.append(.system) }
        for option in hits where !list.contains(option.page) { list.append(option.page) }
        pages = list
    }

    private static func terms(for permission: SystemCapability) -> String {
        switch permission {
        case .device: return "电量 充电 电池 battery"
        case .calendar: return "日程 行程 日历权限"
        case .reminders: return "待办 待办事项 提醒权限"
        case .location: return "定位 定位权限 GPS"
        case .clipboard: return "粘贴板 复制文字 剪贴板权限"
        case .notification: return "通知权限 待发送通知"
        case .haptics: return "脚本触感"
        }
    }

    private static func fold(_ string: String) -> String {
        string.folding(options: [.caseInsensitive, .widthInsensitive, .diacriticInsensitive],
                       locale: Locale(identifier: "en_US_POSIX"))
    }
}
