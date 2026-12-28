import Foundation

public struct ThemePreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let background: String
    public let foreground: String
    public let muted: String
    public let line: String
    public let accent: String
    /// `true` for the system-adaptive default that keeps the kit's dynamic colors untouched.
    public let isSystem: Bool

    public init(
        id: String, name: String, background: String, foreground: String,
        muted: String, line: String, accent: String, isSystem: Bool = false
    ) {
        self.id = id
        self.name = name
        self.background = background
        self.foreground = foreground
        self.muted = muted
        self.line = line
        self.accent = accent
        self.isSystem = isSystem
    }

    /// JS block declaring the `T` theme tokens used by the Scrita kit.
    public var jsSnippet: String {
        Self.themeBlock(background: background, foreground: foreground, muted: muted, line: line, accent: accent)
    }

    public static func themeBlock(background: String, foreground: String, muted: String, line: String, accent: String) -> String {
        """
        const T = {
          bg: new Color("\(background)"),
          fg: new Color("\(foreground)"),
          dim: new Color("\(muted)"),
          line: new Color("\(line)"),
          red: new Color("\(accent)")
        };
        """
    }

    public static let system = ThemePreset(
        id: "system", name: "跟随系统", background: "#F4F1EA", foreground: "#141414",
        muted: "#9A958A", line: "#DDD8CC", accent: "#D71921", isSystem: true
    )

    public static let all: [ThemePreset] = [
        system,
        ThemePreset(id: "nothing-dark", name: "Nothing 黑", background: "#000000", foreground: "#FFFFFF", muted: "#6E6E6A", line: "#2A2A2A", accent: "#D71921"),
        ThemePreset(id: "nothing-light", name: "Nothing 白", background: "#F2F2F0", foreground: "#111111", muted: "#8C8C88", line: "#D9D9D5", accent: "#D71921"),
        ThemePreset(id: "paper", name: "纸张", background: "#F7F4ED", foreground: "#1C1C1C", muted: "#9A958A", line: "#E2DDD0", accent: "#C2410C"),
        ThemePreset(id: "charcoal", name: "炭灰", background: "#1C1C1C", foreground: "#F7F4ED", muted: "#8A867C", line: "#333333", accent: "#E8A33D"),
        ThemePreset(id: "signal", name: "信号绿", background: "#0B0F0C", foreground: "#EAF2EA", muted: "#6B7A6E", line: "#1E2A21", accent: "#4ADE80"),
        ThemePreset(id: "ink", name: "墨蓝", background: "#0A0F1E", foreground: "#E8ECF8", muted: "#6B7490", line: "#1B2338", accent: "#5B8CFF"),
        ThemePreset(id: "sand", name: "沙色", background: "#E9E2D0", foreground: "#2B2A24", muted: "#8F8870", line: "#D6CDB4", accent: "#B45309")
    ]

    public static func makeStarterWidgetCode(name: String, preset: ThemePreset) -> String {
        let safe = name
            .replacingOccurrences(of: "\\", with: "")
            .replacingOccurrences(of: "\"", with: "'")
            .components(separatedBy: .newlines).joined(separator: " ")
        return WidgetTemplates.themedKit(preset) + """
        // \(safe)
        const st = load("scrita_custom.json", { n: 0 });
        if (qp.action === "inc") st.n += 1;
        if (!config.runsInWidget && !qp.action) {
          const i = await menu("\(safe)", "当前 " + st.n, ["+1"]);
          if (i === 0) st.n += 1;
        }
        save("scrita_custom.json", st);
        const w = newWidget();
        if (isLock) {
          lockSummary(w, "\(safe)", String(st.n), "点按计数 +1", "计数", run + "?action=inc");
        } else {
          header(w, "\(safe)", "+1", run + "?action=inc");
          w.addSpacer();
          big(w, st.n, isSmall ? 5 : 8, T.fg);
          w.addSpacer();
          label(w, "TAP HEADER TO ADD", 9, T.dim);
        }
        await show(w);
        """
    }
}

public struct SFSymbolCategory: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let symbols: [String]

    public init(id: String, title: String, symbols: [String]) {
        self.id = id
        self.title = title
        self.symbols = symbols
    }
}

public enum SFSymbolCatalog {
    public static let categories: [SFSymbolCategory] = [
        SFSymbolCategory(id: "weather", title: "天气与自然", symbols: [
            "sun.max.fill", "cloud.sun.fill", "cloud.fill", "cloud.rain.fill", "cloud.bolt.fill",
            "snow", "wind", "moon.stars.fill", "sparkles", "flame.fill", "drop.fill", "leaf.fill",
            "thermometer.medium", "humidity.fill", "aqi.medium", "sunrise.fill"
        ]),
        SFSymbolCategory(id: "system", title: "系统与设备", symbols: [
            "cpu", "memorychip", "internaldrive.fill", "wifi", "antenna.radiowaves.left.and.right",
            "battery.100", "battery.75", "bolt.fill", "iphone", "macbook", "airpodspro",
            "display", "keyboard", "network", "server.rack", "lock.shield.fill"
        ]),
        SFSymbolCategory(id: "charts", title: "图表与数据", symbols: [
            "chart.bar.fill", "chart.xyaxis.line", "chart.pie.fill", "gauge.with.needle.fill",
            "waveform.path.ecg", "percent", "number", "circle.grid.3x3.fill", "square.grid.2x2.fill",
            "rectangle.grid.1x2.fill", "tablecells", "list.bullet.rectangle", "slider.horizontal.3",
            "speedometer", "target", "scope"
        ]),
        SFSymbolCategory(id: "time", title: "时间与效率", symbols: [
            "clock.fill", "timer", "alarm.fill", "hourglass", "calendar", "calendar.badge.clock",
            "checkmark.circle.fill", "checklist", "flag.fill", "bell.fill", "bookmark.fill",
            "star.fill", "bolt.circle.fill", "figure.run", "book.fill", "cup.and.saucer.fill"
        ]),
        SFSymbolCategory(id: "finance", title: "金融与生活", symbols: [
            "yensign.circle.fill", "dollarsign.circle.fill", "eurosign.circle.fill", "creditcard.fill",
            "banknote.fill", "cart.fill", "bag.fill", "gift.fill", "airplane", "car.fill",
            "tram.fill", "map.fill", "location.fill", "music.note", "headphones", "camera.fill"
        ]),
        SFSymbolCategory(id: "status", title: "状态与箭头", symbols: [
            "circle.fill", "checkmark.seal.fill", "exclamationmark.triangle.fill", "xmark.circle.fill",
            "info.circle.fill", "arrow.up.right", "arrow.down.right", "arrow.clockwise",
            "play.fill", "pause.fill", "stop.fill", "plus.circle.fill", "chevron.right",
            "chevron.up", "chevron.down", "ellipsis.circle.fill"
        ]),
        SFSymbolCategory(id: "dev", title: "开发与媒体", symbols: [
            "terminal.fill", "chevron.left.forwardslash.chevron.right", "externaldrive.fill", "globe",
            "link", "paperplane.fill", "qrcode", "waveform",
            "curlybraces", "wrench.and.screwdriver.fill", "doc.text.fill", "folder.fill",
            "magnifyingglass", "slider.vertical.3", "photo.fill", "antenna.radiowaves.left.and.right"
        ])
    ]

    public static var allSymbols: [String] {
        categories.flatMap(\.symbols)
    }

    public static func jsSnippet(for symbol: String, size: Int = 18, hexColor: String = "#FFFFFF") -> String {
        """
        const icon = stack.addImage(SFSymbol.named("\(symbol)").image);
        icon.imageSize = new Size(\(size), \(size));
        icon.tintColor = new Color("\(hexColor)");
        """
    }
}

public struct CodeSnippet: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let symbolName: String
    public let code: String

    public init(id: String, title: String, symbolName: String, code: String) {
        self.id = id
        self.title = title
        self.symbolName = symbolName
        self.code = code
    }

    public static let all: [CodeSnippet] = [
        CodeSnippet(
            id: "kit",
            title: "Scrita kit（主题 + 点阵 + 工具函数）",
            symbolName: "shippingbox",
            code: WidgetTemplates.kit
        ),
        CodeSnippet(
            id: "dot-text",
            title: "点阵大数字",
            symbolName: "circle.grid.3x3.fill",
            code: """
            // 需要 kit
            big(w, "42%", 6, T.fg);
            """
        ),
        CodeSnippet(
            id: "dot-bar",
            title: "点阵进度条行",
            symbolName: "ellipsis",
            code: """
            // 需要 kit
            meter(w, "CPU", 0.42, 18, 9);
            """
        ),
        CodeSnippet(
            id: "header",
            title: "标题行（点击跳转）",
            symbolName: "rectangle.topthird.inset.filled",
            code: """
            // 需要 kit
            header(w, "TITLE", "LIVE", run + "?action=next");
            """
        ),
        CodeSnippet(
            id: "dot-ring",
            title: "点阵环形进度",
            symbolName: "circle.dotted",
            code: """
            function ring(v, size, n, d) {
              const c = canvas(size, size);
              const k = Math.round(Math.min(1, v) * n), r = size / 2 - d;
              for (let i = 0; i < n; i++) {
                const a = -Math.PI / 2 + (i / n) * Math.PI * 2;
                c.setFillColor(i < k ? T.red : T.line);
                c.fillEllipse(new Rect(size / 2 + Math.cos(a) * r - d / 2, size / 2 + Math.sin(a) * r - d / 2, d, d));
              }
              return c.getImage();
            }
            """
        ),
        CodeSnippet(
            id: "sparkline",
            title: "迷你柱状趋势",
            symbolName: "chart.bar.fill",
            code: """
            function spark(values, W, H) {
              const c = canvas(W, H);
              const lo = Math.min(...values), hi = Math.max(...values), bw = W / values.length;
              values.forEach((v, i) => {
                const h = 6 + ((v - lo) / (hi - lo || 1)) * (H - 6);
                c.setFillColor(i === values.length - 1 ? T.red : T.line);
                c.fillRect(new Rect(i * bw + 2, H - h, bw - 4, h));
              });
              return c.getImage();
            }
            """
        ),
        CodeSnippet(
            id: "interactive-pill",
            title: "点击交互按钮",
            symbolName: "hand.tap",
            code: """
            const btn = w.addStack();
            btn.url = run + "?action=toggle";
            btn.setPadding(4, 10, 4, 10);
            btn.cornerRadius = 8;
            btn.backgroundColor = T.red;
            const bt = btn.addText("TOGGLE");
            bt.font = Font.boldMonospacedSystemFont(10);
            bt.textColor = Color.white();
            """
        ),
        CodeSnippet(
            id: "request-safe",
            title: "JSON 请求 + 离线回退",
            symbolName: "network",
            code: """
            let value = "offline", live = false;
            try {
              const req = new Request("https://api.example.com/status");
              req.timeoutInterval = 5;
              const data = await req.loadJSON();
              value = String(data.status ?? value);
              live = true;
            } catch (e) {
              console.warn("fallback: " + e.message);
            }
            """
        ),
        CodeSnippet(
            id: "persist-state",
            title: "状态持久化",
            symbolName: "internaldrive",
            code: """
            // 需要 kit
            const st = load("scrita_state.json", { count: 0 });
            if (qp.action === "inc") st.count += 1;
            save("scrita_state.json", st);
            """
        ),
        CodeSnippet(
            id: "alert-menu",
            title: "应用内菜单",
            symbolName: "list.bullet.rectangle",
            code: """
            // 需要 kit
            if (!config.runsInWidget) {
              const i = await menu(Script.name(), "请选择操作", ["刷新数据"]);
              if (i === 0) console.log("refresh");
            }
            """
        ),
        CodeSnippet(
            id: "family-branch",
            title: "多尺寸自适应",
            symbolName: "rectangle.3.group",
            code: """
            // kit 已提供 fam / isSmall / isLock / show(w)
            if (isLock) {
              label(w, "TITLE", 10, T.dim);
            } else if (isSmall) {
              big(w, "42", 5, T.fg);
            } else {
              big(w, "42", 8, T.fg);
            }
            await show(w);
            """
        )
    ]
}

public struct VectorIconItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let commands: String

    public init(id: String, name: String, category: String, commands: String) {
        self.id = id
        self.name = name
        self.category = category
        self.commands = commands
    }
}

/// 20 geometric 24×24 icons (Lucide / MIT inspired) rendered offline via Scriptable DrawContext + Path.
public enum VectorIconCatalog {
    public static let all: [VectorIconItem] = [
        VectorIconItem(id: "zap", name: "zap", category: "系统", commands: "p.addLines([pt(13,2),pt(4,14),pt(11,14),pt(10,22),pt(20,10),pt(13,10)]);p.closeSubpath();"),
        VectorIconItem(id: "sun", name: "sun", category: "天气", commands: "p.addEllipse(rc(8,8,8,8));[[12,2,12,5],[12,19,12,22],[2,12,5,12],[19,12,22,12],[5,5,7,7],[17,17,19,19],[5,19,7,17],[17,7,19,5]].forEach(l=>{p.move(pt(l[0],l[1]));p.addLine(pt(l[2],l[3]));});"),
        VectorIconItem(id: "moon", name: "moon", category: "天气", commands: "p.addArc(pt(12,12),8,0.4,5.4,false);p.addQuadCurve(pt(19.3,15.1),pt(11,11));"),
        VectorIconItem(id: "clock", name: "clock", category: "时间", commands: "p.addEllipse(rc(3,3,18,18));p.move(pt(12,7));p.addLine(pt(12,12));p.addLine(pt(16,14));"),
        VectorIconItem(id: "check-circle", name: "check-circle", category: "状态", commands: "p.addEllipse(rc(3,3,18,18));p.move(pt(8,12.5));p.addLine(pt(11,15.5));p.addLine(pt(16.5,9.5));"),
        VectorIconItem(id: "plus", name: "plus", category: "操作", commands: "p.move(pt(12,5));p.addLine(pt(12,19));p.move(pt(5,12));p.addLine(pt(19,12));"),
        VectorIconItem(id: "minus", name: "minus", category: "操作", commands: "p.move(pt(5,12));p.addLine(pt(19,12));"),
        VectorIconItem(id: "arrow-up-right", name: "arrow-up-right", category: "箭头", commands: "p.move(pt(7,17));p.addLine(pt(17,7));p.move(pt(8,7));p.addLine(pt(17,7));p.addLine(pt(17,16));"),
        VectorIconItem(id: "refresh", name: "refresh", category: "操作", commands: "p.addArc(pt(12,12),8,-0.8,4.6,false);p.move(pt(18,4));p.addLine(pt(18,9));p.addLine(pt(13,9));"),
        VectorIconItem(id: "calendar", name: "calendar", category: "时间", commands: "p.addRoundedRect(rc(3,5,18,16),2,2);p.move(pt(3,10));p.addLine(pt(21,10));p.move(pt(8,3));p.addLine(pt(8,7));p.move(pt(16,3));p.addLine(pt(16,7));"),
        VectorIconItem(id: "activity", name: "activity", category: "图表", commands: "p.addLines([pt(2,12),pt(6,12),pt(9,4),pt(14,20),pt(17,12),pt(22,12)]);"),
        VectorIconItem(id: "bar-chart", name: "bar-chart", category: "图表", commands: "p.move(pt(6,20));p.addLine(pt(6,14));p.move(pt(12,20));p.addLine(pt(12,6));p.move(pt(18,20));p.addLine(pt(18,10));"),
        VectorIconItem(id: "battery", name: "battery", category: "系统", commands: "p.addRoundedRect(rc(2,7,17,10),2,2);p.move(pt(21,10));p.addLine(pt(21,14));p.addRect(rc(5,10,9,4));"),
        VectorIconItem(id: "terminal", name: "terminal", category: "开发", commands: "p.move(pt(4,17));p.addLine(pt(10,11));p.addLine(pt(4,5));p.move(pt(12,19));p.addLine(pt(20,19));"),
        VectorIconItem(id: "code", name: "code", category: "开发", commands: "p.move(pt(16,18));p.addLine(pt(22,12));p.addLine(pt(16,6));p.move(pt(8,6));p.addLine(pt(2,12));p.addLine(pt(8,18));"),
        VectorIconItem(id: "layers", name: "layers", category: "界面", commands: "p.addLines([pt(12,3),pt(21,8),pt(12,13),pt(3,8)]);p.closeSubpath();p.move(pt(3,13));p.addLine(pt(12,18));p.addLine(pt(21,13));p.move(pt(3,17));p.addLine(pt(12,22));p.addLine(pt(21,17));"),
        VectorIconItem(id: "bell", name: "bell", category: "状态", commands: "p.move(pt(6,17));p.addLine(pt(18,17));p.addLine(pt(16,10));p.addQuadCurve(pt(8,10),pt(12,3));p.addLine(pt(6,17));p.move(pt(10,20));p.addLine(pt(14,20));"),
        VectorIconItem(id: "bookmark", name: "bookmark", category: "界面", commands: "p.addLines([pt(6,3),pt(18,3),pt(18,21),pt(12,16),pt(6,21)]);p.closeSubpath();"),
        VectorIconItem(id: "target", name: "target", category: "状态", commands: "p.addEllipse(rc(3,3,18,18));p.addEllipse(rc(8,8,8,8));p.move(pt(12,11.5));p.addLine(pt(12,12.5));"),
        VectorIconItem(id: "flame", name: "flame", category: "天气", commands: "p.move(pt(12,3));p.addQuadCurve(pt(18,13),pt(18,7));p.addQuadCurve(pt(12,21),pt(18,19));p.addQuadCurve(pt(6,13),pt(6,19));p.addQuadCurve(pt(12,3),pt(6,7));")
    ]

    public static func jsSnippet(for icon: VectorIconItem, size: Int = 24, strokeWidth: Double = 2.0, hexColor: String = "#141414") -> String {
        """
        function icon_\(icon.id.replacingOccurrences(of: "-", with: "_"))(sz = \(size), color = new Color("\(hexColor)")) {
          const s = sz / 24;
          const pt = (x, y) => new Point(x * s, y * s);
          const rc = (x, y, w, h) => new Rect(x * s, y * s, w * s, h * s);
          const c = new DrawContext();
          c.size = new Size(sz, sz); c.opaque = false; c.respectScreenScale = true;
          c.setStrokeColor(color); c.setLineWidth(\(String(format: "%.1f", strokeWidth)) * s);
          const p = new Path();
          \(icon.commands)
          c.addPath(p); c.strokePath();
          return c.getImage();
        }
        """
    }
}

public struct OpenSourceReference: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let license: String
    public let category: String
    public let summary: String
    public let url: String
    public let scriptableNote: String

    public init(id: String, name: String, license: String, category: String, summary: String, url: String, scriptableNote: String) {
        self.id = id
        self.name = name
        self.license = license
        self.category = category
        self.summary = summary
        self.url = url
        self.scriptableNote = scriptableNote
    }

    public static let all: [OpenSourceReference] = [
        OpenSourceReference(
            id: "sf-symbols",
            name: "SF Symbols",
            license: "Apple Native",
            category: "图标",
            summary: "iOS 原生 6000+ 矢量符号，支持字重与染色。",
            url: "https://developer.apple.com/sf-symbols/",
            scriptableNote: "离线直用：SFSymbol.named(\"name\").image"
        ),
        OpenSourceReference(
            id: "lucide",
            name: "Lucide Icons",
            license: "ISC",
            category: "图标",
            summary: "1500+ 极简 24×24 几何线条图标，适合 Nothing / Lovable 风。",
            url: "https://lucide.dev/",
            scriptableNote: "工具箱「图标 → 矢量」已内置 20 个离线 Path 图标"
        ),
        OpenSourceReference(
            id: "phosphor",
            name: "Phosphor Icons",
            license: "MIT",
            category: "图标",
            summary: "1200+ 灵活图标家族，提供 Thin / Regular / Bold / Fill / Duotone。",
            url: "https://phosphoricons.com/",
            scriptableNote: "可转 DrawContext Path 或通过 Request 缓存 SVG/PNG"
        ),
        OpenSourceReference(
            id: "tabler",
            name: "Tabler Icons",
            license: "MIT",
            category: "图标",
            summary: "5500+ 可调描边宽度的开源 SVG 图标库。",
            url: "https://tabler.io/icons",
            scriptableNote: "与 Lucide 同网格，适合补充仪表盘图标"
        ),
        OpenSourceReference(
            id: "simple-icons",
            name: "Simple Icons",
            license: "CC0",
            category: "品牌",
            summary: "3200+ 常见服务与开发工具官方单色 Brand Logo。",
            url: "https://simpleicons.org/",
            scriptableNote: "适合 GitHub / Notion / Spotify 等组件徽标"
        ),
        OpenSourceReference(
            id: "scriptable-docs",
            name: "Scriptable Official Docs",
            license: "Official",
            category: "文档",
            summary: "官方 API 参考，含 iOS 17+ addButton / addToggle / addProgress。",
            url: "https://scriptable.app/docs/reference/listwidget/",
            scriptableNote: "Scrita 已同步支持原生按钮、开关、进度与 stack.setAction"
        ),
        OpenSourceReference(
            id: "awesome-scriptable",
            name: "awesome-scriptable",
            license: "MIT",
            category: "参考",
            summary: "GitHub 精选 Scriptable 小组件与自动化脚本合集。",
            url: "https://github.com/dersvenhesse/awesome-scriptable",
            scriptableNote: "覆盖日历、天气、财务、开发、效率等分类"
        ),
        OpenSourceReference(
            id: "scriptable-ios-widgets",
            name: "Scriptable-IOSWidgets",
            license: "MIT",
            category: "参考",
            summary: "单主题色、深浅自适应、锁屏适配与 Keychain 安全存储范式。",
            url: "https://github.com/rushhiii/Scriptable-IOSWidgets",
            scriptableNote: "离线优先：断网时展示上次成功缓存"
        )
    ]
}

public struct ScriptableAPIDocItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let signature: String
    public let summary: String
    public let example: String

    public init(id: String, name: String, signature: String, summary: String, example: String) {
        self.id = id
        self.name = name
        self.signature = signature
        self.summary = summary
        self.example = example
    }

    public static let all: [ScriptableAPIDocItem] = [
        ScriptableAPIDocItem(
            id: "listwidget",
            name: "ListWidget",
            signature: "new ListWidget()",
            summary: "小组件根容器，支持 backgroundColor、refreshAfterDate、setPadding、spacing、url 与 present*。",
            example: "const w = new ListWidget();\nw.backgroundColor = Color.dynamic(new Color(\"#F4F1EA\"), new Color(\"#0B0B0B\"));\nw.refreshAfterDate = new Date(Date.now() + 900000);"
        ),
        ScriptableAPIDocItem(
            id: "lock-screen",
            name: "锁屏布局",
            signature: "config.widgetFamily / addAccessoryWidgetBackground",
            summary: "行内只放一行，圆形居中显示一个数值，矩形保留两到三行。用 widget.url 提供点击入口，隐藏账户和联系方式。",
            example: #"""
const family = config.widgetFamily;
const round = family === "accessoryCircular";
const inline = family === "accessoryInline";
const w = new ListWidget();
w.addAccessoryWidgetBackground = round;
w.setPadding(0, 0, 0, 0);
const t = w.addText(round ? "72%" : "电量 · 72%");
t.lineLimit = 1;
if (round || inline) t.centerAlignText();
Script.setWidget(w);
Script.complete();
"""#
        ),
        ScriptableAPIDocItem(
            id: "interactive-controls",
            name: "iOS 17+ 交互控件",
            signature: "addButton / addToggle / addProgress / setAction",
            summary: "Scriptable 新版原生交互按钮、开关、刷新按钮、进度条/环；通过 args.widgetAction 读取触发。",
            example: "w.addProgress(72, { style: \"linear\", progressColor: new Color(\"#D71921\") });\nw.addButton(\"+1\", { id: \"inc\" });\nw.addRefreshButton(\"刷新\");"
        ),
        ScriptableAPIDocItem(
            id: "widgetstack",
            name: "WidgetStack",
            signature: "parent.addStack()",
            summary: "水平/垂直容器，支持 layoutVertically()、cornerRadius、borderWidth、url 与 setAction(title, {id})。",
            example: "const s = w.addStack();\ns.layoutVertically();\ns.spacing = 6;\ns.setAction(\"切换\", { id: \"next\" });"
        ),
        ScriptableAPIDocItem(
            id: "color-dynamic",
            name: "Color.dynamic",
            signature: "Color.dynamic(light, dark)",
            summary: "纯色深浅模式自适应，符合 Nothing / Lovable 高对比极简规范。",
            example: "const bg = Color.dynamic(new Color(\"#F7F4ED\"), new Color(\"#0D0D0C\"));\nconst fg = Color.dynamic(new Color(\"#181817\"), new Color(\"#F5F3EE\"));"
        ),
        ScriptableAPIDocItem(
            id: "drawcontext",
            name: "DrawContext",
            signature: "new DrawContext()",
            summary: "位图画布，务必设置 respectScreenScale = true，尺寸建议 ≤ 600pt。",
            example: "const ctx = new DrawContext();\nctx.size = new Size(120, 120);\nctx.opaque = false;\nctx.respectScreenScale = true;"
        ),
        ScriptableAPIDocItem(
            id: "sfsymbol",
            name: "SFSymbol",
            signature: "SFSymbol.named(name)",
            summary: "零网络调用 iOS 系统矢量图标，支持 imageSize 与 tintColor。",
            example: SFSymbolCatalog.jsSnippet(for: "bolt.fill", size: 18, hexColor: "#D71921")
        ),
        ScriptableAPIDocItem(
            id: "calendar-reminder",
            name: "CalendarEvent & Reminder",
            signature: "await CalendarEvent.today()",
            summary: "在系统接口中开启日历或提醒事项。关闭网络并点应用运行，确认后最多返回 20 条。自动预览使用示例数据。",
            example: """
            if (config.runsInApp) {
              try {
                const events = await CalendarEvent.today()
                const todos = await Reminder.allIncomplete()
                w.addText(events.length + " 项日程 · " + todos.length + " 项待办")
              } catch { w.addText("请检查日历与提醒权限") }
            }
            """
        ),
        ScriptableAPIDocItem(
            id: "device-state", name: "设备状态", signature: "Device.batteryLevel() / Device.isCharging()",
            summary: "手动预览可以读取本机状态。关闭接口或自动预览时使用示例值，设备无法提供电量时返回 -1。",
            example: "const level = Device.batteryLevel()\nw.addText(level < 0 ? \"电量不可用\" : Math.round(level * 100) + \"%\")"
        ),
        ScriptableAPIDocItem(
            id: "system-access", name: "系统接口", signature: "config.runsInApp / config.scritaSystemCapabilities",
            summary: "在设置中启用需要的接口和脚本表单。应用运行时，除设备状态外每次请求都要确认。日历、提醒、大致位置及剪贴板读取仅允许离线使用。",
            example: """
            const enabled = config.scritaSystemCapabilities
            if (config.runsInApp && (!enabled || enabled.includes("location"))) {
              try {
                const point = await Location.current()
                w.addText(point.latitude.toFixed(2) + "°, " + point.longitude.toFixed(2) + "°")
              } catch { w.addText("未获取位置") }
            }
            """
        ),
        ScriptableAPIDocItem(
            id: "clipboard", name: "剪贴板", signature: "Pasteboard.copyString(text) / Pasteboard.pasteString()",
            summary: "应用运行时一次可读或写 4,000 字以内的文本。读取私人数据后本次运行不能再复制、发送通知或触发反馈。",
            example: """
            if (config.runsInApp) {
              try { Pasteboard.copyString("来自 Scrita") }
              catch { w.addText("未复制") }
            }
            """
        ),
        ScriptableAPIDocItem(
            id: "local-notification", name: "本地通知与触感", signature: "await n.schedule() / HapticFeedback.light()",
            summary: "通知限 30 天内，每次应用运行限一条，可在设置中撤销待发送的通知。Scrita 触感扩展需要 HapticFeedback 可用。",
            example: """
            if (config.runsInApp) {
              try {
                const n = new Notification()
                n.title = "休息片刻"
                n.setTriggerDate(new Date(Date.now() + 60000))
                await n.schedule()
              } catch { w.addText("未安排通知") }
            }
            """
        ),
        ScriptableAPIDocItem(
            id: "request",
            name: "Request",
            signature: "new Request(url)",
            summary: "手动运行并开启联网后可请求 HTTPS。用 response.statusCode 检查状态，自动预览请提供离线回退。",
            example: "const req = new Request(\"https://api.example.com\");\nreq.timeoutInterval = 6;\nconst json = await req.loadJSON();"
        ),
        ScriptableAPIDocItem(
            id: "filemanager",
            name: "FileManager",
            signature: "FileManager.local()",
            summary: "读写沙盒本地文件，支持 listContents 与离线缓存。",
            example: "const fm = FileManager.local();\nconst p = fm.joinPath(fm.documentsDirectory(), \"state.json\");\nfm.writeString(p, JSON.stringify({ n: 1 }));"
        ),
        ScriptableAPIDocItem(
            id: "keychain",
            name: "Keychain",
            signature: "Keychain.get(key)",
            summary: "Scrita 的虚拟 Keychain 仅用于本次会话。代码更改或退出时清除。避免在脚本和参数中填写密钥。",
            example: "if (!Keychain.contains(\"token\")) Keychain.set(\"token\", \"\");\nconst token = Keychain.get(\"token\");"
        ),
        ScriptableAPIDocItem(
            id: "session-login",
            name: "登录与安全输入",
            signature: "Alert.addSecureTextField / Request",
            summary: "应用运行时输入令牌，验证成功后保存。仅对可信服务使用，勿输出密码或响应正文。",
            example: #"""
if (config.runsInApp) {
  const a = new Alert();
  a.title = "连接账户";
  a.addSecureTextField("Token");
  a.addAction("验证");
  a.addCancelAction("取消");
  if (await a.presentAlert() === 0) {
    const token = a.textFieldValue(0);
    const r = new Request("https://api.example.com/me");
    r.headers = {Authorization: "Bearer " + token};
    await r.loadString();
    if (r.response.statusCode === 200) Keychain.set("token", token);
  }
}
"""#
        ),
        ScriptableAPIDocItem(
            id: "session-web",
            name: "内嵌网页",
            signature: "Safari.openInApp / WebView.present",
            summary: "确认域名后在临时浏览器打开 HTTPS 网页。网页与 Request 的 Cookie 隔离，不提供网页脚本注入。",
            example: "if (config.runsInApp) await Safari.openInApp(\"https://example.org\");"
        ),
        ScriptableAPIDocItem(
            id: "alert-params",
            name: "Alert & args.queryParameters",
            signature: "new Alert() / args.queryParameters",
            summary: "Scriptable 内点 ▶ 弹出菜单，桌面点击通过 widgetAction 或 queryParameters 交互。",
            example: "const qp = args.queryParameters || {};\nif (!config.runsInWidget && !qp.action) {\n  const a = new Alert();\n  a.addAction(\"确定\");\n  await a.presentSheet();\n}"
        )
    ]
}

public enum RequestCodeGenerator {
    public static func generateScriptableRequestJS(
        url: String,
        method: String = "GET",
        headers: [String: String] = [:]
    ) -> String {
        let escapedURL = url.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        var lines = [
            "try {",
            "  const req = new Request(\"\(escapedURL)\");",
            "  req.method = \"\(method.uppercased())\";",
            "  req.timeoutInterval = 8;"
        ]
        if !headers.isEmpty {
            let pairs = headers.sorted { $0.key < $1.key }.map { k, v in
                "\"\(k.replacingOccurrences(of: "\"", with: "\\\""))\": \"\(v.replacingOccurrences(of: "\"", with: "\\\""))\""
            }.joined(separator: ", ")
            lines.append("  req.headers = { \(pairs) };")
        }
        lines.append("  const data = await req.loadJSON();")
        lines.append("  console.log(data);")
        lines.append("} catch (e) {")
        lines.append("  console.warn(\"请求失败，启用离线数据: \" + e.message);")
        lines.append("}")
        return lines.joined(separator: "\n")
    }

    /// Generates a compact JSON schema summary (~50-80 tokens) for AI prompts instead of pasting huge raw JSON.
    public static func compactSchemaSummary(from rawBody: String, maxChars: Int = 360) -> String {
        guard let data = rawBody.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) else {
            return String(rawBody.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxChars))
        }
        let summary = describe(obj, depth: 0)
        return summary.count <= maxChars ? summary : String(summary.prefix(maxChars)) + "…"
    }

    private static func describe(_ value: Any, depth: Int) -> String {
        if value is NSNull { return "null" }
        #if canImport(Darwin)
        if let num = value as? NSNumber {
            if CFGetTypeID(num) == CFBooleanGetTypeID() { return "Bool" }
            return "Number"
        }
        if value is Bool { return "Bool" }
        #else
        if value is Bool { return "Bool" }
        if let num = value as? NSNumber {
            if num === NSNumber(value: true) || num === NSNumber(value: false) || String(cString: num.objCType) == "c" {
                return "Bool"
            }
            return "Number"
        }
        if value is Int || value is Double || value is Float { return "Number" }
        #endif
        if value is String { return "String" }
        if depth >= 3 { return "…" }
        if let dict = value as? [String: Any] {
            let keys = dict.keys.sorted().prefix(8)
            let parts = keys.map { "\($0): \(describe(dict[$0]!, depth: depth + 1))" }
            let more = dict.count > 8 ? ", …+\(dict.count - 8)" : ""
            return "{ \(parts.joined(separator: ", "))\(more) }"
        }
        if let arr = value as? [Any] {
            guard let first = arr.first else { return "[]" }
            return "[\(describe(first, depth: depth + 1))]"
        }
        return String(describing: type(of: value))
    }
}
