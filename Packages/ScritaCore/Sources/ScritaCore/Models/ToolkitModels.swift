import Foundation

public struct GradientPreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let hexColors: [String]
    public let locations: [Double]
    public let startPoint: WidgetPointValue
    public let endPoint: WidgetPointValue

    public var jsSnippet: String {
        Self.generateScriptableJS(hexColors: hexColors, locations: locations, start: startPoint, end: endPoint)
    }

    public init(
        id: String,
        name: String,
        hexColors: [String],
        locations: [Double] = [0, 0.5, 1],
        startPoint: WidgetPointValue = WidgetPointValue(x: 0, y: 0),
        endPoint: WidgetPointValue = WidgetPointValue(x: 1, y: 1)
    ) {
        self.id = id
        self.name = name
        self.hexColors = hexColors
        self.locations = locations
        self.startPoint = startPoint
        self.endPoint = endPoint
    }

    public static func generateScriptableJS(
        hexColors: [String],
        locations: [Double] = [],
        start: WidgetPointValue = WidgetPointValue(x: 0, y: 0),
        end: WidgetPointValue = WidgetPointValue(x: 1, y: 1),
        targetVar: String = "w"
    ) -> String {
        let colorsExpr = hexColors.map { "new Color(\"\($0)\")" }.joined(separator: ", ")
        let locs: [Double]
        if locations.count == hexColors.count {
            locs = locations
        } else if hexColors.count <= 1 {
            locs = [0]
        } else {
            locs = hexColors.indices.map { Double($0) / Double(hexColors.count - 1) }
        }
        let locExpr = locs.map { String(format: "%.2f", $0) }.joined(separator: ", ")
        return """
        const bg = new LinearGradient();
        bg.colors = [\(colorsExpr)];
        bg.locations = [\(locExpr)];
        bg.startPoint = new Point(\(formatNum(start.x)), \(formatNum(start.y)));
        bg.endPoint = new Point(\(formatNum(end.x)), \(formatNum(end.y)));
        \(targetVar).backgroundGradient = bg;
        """
    }

    public static func makeStarterWidgetCode(name: String, preset: GradientPreset) -> String {
        let gradJS = preset.jsSnippet
        return """
        // Scrita · \(name)
        const family = config.widgetFamily || "medium";
        const isLock = family.startsWith("accessory");
        const isSmall = family === "small";
        const fm = FileManager.local();
        const statePath = fm.joinPath(fm.documentsDirectory(), "scrita_custom_state.json");
        let count = 1;
        try {
          if (fm.fileExists(statePath)) count = JSON.parse(fm.readString(statePath)).count || 1;
        } catch (e) {}
        const qp = args.queryParameters || {};
        if (qp.action === "inc") {
          count += 1;
          try { fm.writeString(statePath, JSON.stringify({ count })); } catch (e) {}
        }
        if (!config.runsInWidget && !qp.action) {
          const alert = new Alert();
          alert.title = "\(name)";
          alert.message = "当前计数：" + count;
          alert.addAction("+1");
          alert.addCancelAction("仅预览");
          if ((await alert.presentSheet()) === 0) {
            count += 1;
            try { fm.writeString(statePath, JSON.stringify({ count })); } catch (e) {}
          }
        }

        const w = new ListWidget();
        w.setPadding(isLock ? 6 : 16, isLock ? 8 : 16, isLock ? 6 : 16, isLock ? 8 : 16);
        w.spacing = isLock ? 3 : 8;
        if (!isLock) {
        \(gradJS.split(separator: "\n").map { "  " + $0 }.joined(separator: "\n"))
        }

        const top = w.addStack();
        top.centerAlignContent();
        const t = top.addText("\(name)");
        t.font = Font.semiboldSystemFont(isLock ? 11 : 13);
        t.textColor = Color.white();
        top.addSpacer();
        if (!isLock) {
          const badge = top.addStack();
          badge.url = "scriptable:///run/" + encodeURIComponent(Script.name()) + "?action=inc";
          badge.setPadding(3, 9, 3, 9);
          badge.cornerRadius = 9;
          badge.backgroundColor = new Color("#FFFFFF", 0.24);
          const bt = badge.addText("+1");
          bt.font = Font.semiboldMonospacedSystemFont(10);
          bt.textColor = Color.white();
        }

        const num = w.addText(String(count));
        num.font = Font.boldRoundedSystemFont(isLock ? 24 : (isSmall ? 34 : 42));
        num.textColor = Color.white();

        if (!isLock) {
          const sub = w.addText("\(preset.name)渐变 · 点击右上角交互");
          sub.font = Font.mediumSystemFont(11);
          sub.textColor = new Color("#FFFFFF", 0.78);
        }

        if (config.runsInWidget) {
          Script.setWidget(w);
        } else {
          if (isSmall) await w.presentSmall();
          else if (family === "large") await w.presentLarge();
          else await w.presentMedium();
        }
        Script.complete();
        """
    }

    private static func formatNum(_ v: Double) -> String {
        v == floor(v) ? String(Int(v)) : String(format: "%.1f", v)
    }

    public static let all: [GradientPreset] = [
        GradientPreset(id: "aurora-indigo", name: "极光紫蓝", hexColors: ["#4C1D95", "#312E81", "#0F172A"]),
        GradientPreset(id: "sunset-coral", name: "落日珊瑚", hexColors: ["#F97316", "#E11D48", "#581C87"]),
        GradientPreset(id: "emerald-deep", name: "翡翠深海", hexColors: ["#059669", "#0D9488", "#0F172A"]),
        GradientPreset(id: "neon-violet", name: "霓虹粉紫", hexColors: ["#EC4899", "#8B5CF6", "#1E3A8A"]),
        GradientPreset(id: "sky-royal", name: "晴空暮蓝", hexColors: ["#0284C7", "#4F46E5", "#312E81"]),
        GradientPreset(id: "amber-plum", name: "琥珀流金", hexColors: ["#F59E0B", "#EA580C", "#581C87"]),
        GradientPreset(id: "rose-dusk", name: "玫瑰暮紫", hexColors: ["#F43F5E", "#A855F7", "#1E1B4B"]),
        GradientPreset(id: "mint-cyan", name: "薄荷青柠", hexColors: ["#10B981", "#06B6D4", "#0C4A6E"]),
        GradientPreset(id: "titanium", name: "钛金暗夜", hexColors: ["#334155", "#1E293B", "#090D16"]),
        GradientPreset(id: "glacier", name: "极简冰川", hexColors: ["#E0F2FE", "#BAE6FD", "#6366F1"])
    ]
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
            id: "gradient",
            title: "三色对角渐变背景",
            symbolName: "paintpalette",
            code: GradientPreset.all[0].jsSnippet
        ),
        CodeSnippet(
            id: "glass-card",
            title: "半透明子卡片",
            symbolName: "rectangle.roundedtop",
            code: """
            const card = w.addStack();
            card.layoutVertically();
            card.spacing = 4;
            card.setPadding(10, 12, 10, 12);
            card.cornerRadius = 12;
            card.backgroundColor = new Color("#FFFFFF", 0.14);
            const cardTitle = card.addText("卡片标题");
            cardTitle.font = Font.semiboldSystemFont(12);
            cardTitle.textColor = Color.white();
            """
        ),
        CodeSnippet(
            id: "ring-gauge",
            title: "DrawContext 高清圆环",
            symbolName: "circle.dashed",
            code: """
            const size = 84, lw = 8, r = (size - lw) / 2 - 2, cx = size / 2, cy = size / 2;
            const ctx = new DrawContext();
            ctx.size = new Size(size, size);
            ctx.opaque = false;
            ctx.respectScreenScale = true;
            ctx.setStrokeColor(new Color("#FFFFFF", 0.2));
            ctx.setLineWidth(lw);
            const bgPath = new Path();
            bgPath.addEllipse(new Rect(cx - r, cy - r, r * 2, r * 2));
            ctx.addPath(bgPath);
            ctx.strokePath();
            ctx.setStrokeColor(new Color("#38BDF8"));
            const fgPath = new Path();
            fgPath.addArc(new Point(cx, cy), r, -Math.PI / 2, Math.PI * 0.9, false);
            ctx.addPath(fgPath);
            ctx.strokePath();
            const ringImg = w.addImage(ctx.getImage());
            ringImg.imageSize = new Size(size, size);
            """
        ),
        CodeSnippet(
            id: "interactive-pill",
            title: "点击交互按钮",
            symbolName: "hand.tap",
            code: """
            const btn = w.addStack();
            btn.url = "scriptable:///run/" + encodeURIComponent(Script.name()) + "?action=toggle";
            btn.setPadding(5, 11, 5, 11);
            btn.cornerRadius = 10;
            btn.backgroundColor = new Color("#FFFFFF", 0.22);
            const label = btn.addText("切换状态 ›");
            label.font = Font.semiboldSystemFont(11);
            label.textColor = Color.white();
            """
        ),
        CodeSnippet(
            id: "request-safe",
            title: "JSON 请求 + 离线回退",
            symbolName: "network",
            code: """
            let value = "离线示例";
            try {
              const req = new Request("https://api.example.com/status");
              req.timeoutInterval = 5;
              const data = await req.loadJSON();
              value = String(data.status ?? value);
            } catch (e) {
              console.warn("fallback: " + e.message);
            }
            """
        ),
        CodeSnippet(
            id: "persist-state",
            title: "FileManager 状态持久化",
            symbolName: "internaldrive",
            code: """
            const fm = FileManager.local();
            const statePath = fm.joinPath(fm.documentsDirectory(), "scrita_state.json");
            let state = { count: 0 };
            try {
              if (fm.fileExists(statePath)) state = JSON.parse(fm.readString(statePath));
            } catch (e) {}
            function saveState(next) {
              try { fm.writeString(statePath, JSON.stringify(next)); } catch (e) {}
            }
            """
        ),
        CodeSnippet(
            id: "alert-menu",
            title: "Scriptable 应用内菜单",
            symbolName: "list.bullet.rectangle",
            code: """
            if (!config.runsInWidget) {
              const alert = new Alert();
              alert.title = Script.name();
              alert.message = "请选择操作";
              alert.addAction("刷新数据");
              alert.addCancelAction("仅预览组件");
              const idx = await alert.presentSheet();
              if (idx === 0) console.log("刷新触发");
            }
            """
        ),
        CodeSnippet(
            id: "family-branch",
            title: "多尺寸自适应分支",
            symbolName: "rectangle.3.group",
            code: """
            const family = config.widgetFamily || "medium";
            const isSmall = family === "small";
            const isLarge = family === "large";
            const isLock = family.startsWith("accessory");
            if (config.runsInWidget) {
              Script.setWidget(w);
            } else {
              if (isSmall) await w.presentSmall();
              else if (isLarge) await w.presentLarge();
              else await w.presentMedium();
            }
            Script.complete();
            """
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
            summary: "小组件根容器，支持 backgroundGradient、backgroundColor、backgroundImage、setPadding、spacing、url 与 presentSmall/Medium/Large()。",
            example: "const w = new ListWidget();\nw.setPadding(14, 14, 14, 14);\nw.addText(\"Hello\");"
        ),
        ScriptableAPIDocItem(
            id: "widgetstack",
            name: "WidgetStack",
            signature: "parent.addStack()",
            summary: "水平或垂直布局容器，支持 layoutVertically()、cornerRadius、backgroundColor、borderColor、borderWidth 及独立点击 url。",
            example: "const s = w.addStack();\ns.layoutVertically();\ns.spacing = 6;\ns.cornerRadius = 12;"
        ),
        ScriptableAPIDocItem(
            id: "lineargradient",
            name: "LinearGradient",
            signature: "new LinearGradient()",
            summary: "原生线性渐变，配合 colors、locations、startPoint(0,0) 与 endPoint(1,1) 绘制柔和斜向渐变背景。",
            example: GradientPreset.all[1].jsSnippet
        ),
        ScriptableAPIDocItem(
            id: "drawcontext",
            name: "DrawContext",
            signature: "new DrawContext()",
            summary: "位图画布，务必设置 ctx.respectScreenScale = true 保持真机 Retina 清晰度；支持 Path、fill/stroke 与 drawTextInRect。",
            example: "const ctx = new DrawContext();\nctx.size = new Size(100, 100);\nctx.opaque = false;\nctx.respectScreenScale = true;"
        ),
        ScriptableAPIDocItem(
            id: "path",
            name: "Path",
            signature: "new Path()",
            summary: "矢量路径对象，支持 move、addLine、addLines、addEllipse、addRoundedRect、addArc、addQuadCurve 与 closeSubpath。",
            example: "const p = new Path();\np.addRoundedRect(new Rect(0, 0, 120, 12), 6, 6);\nctx.addPath(p);\nctx.fillPath();"
        ),
        ScriptableAPIDocItem(
            id: "request",
            name: "Request",
            signature: "new Request(url)",
            summary: "异步网络请求对象，支持 loadJSON()、loadString()、loadImage()、headers 与 timeoutInterval；建议包裹 try/catch。",
            example: "const req = new Request(\"https://api.example.com\");\nreq.timeoutInterval = 5;\nconst json = await req.loadJSON();"
        ),
        ScriptableAPIDocItem(
            id: "sfsymbol",
            name: "SFSymbol",
            signature: "SFSymbol.named(name)",
            summary: "加载 iOS 系统 SF Symbols 矢量图标，可结合 imageSize 与 tintColor 自定义大小与颜色。",
            example: SFSymbolCatalog.jsSnippet(for: "sparkles", size: 20, hexColor: "#FDE047")
        ),
        ScriptableAPIDocItem(
            id: "filemanager",
            name: "FileManager",
            signature: "FileManager.local()",
            summary: "读写沙盒本地文件，推荐与 args.queryParameters 搭配持久化交互式组件状态。",
            example: "const fm = FileManager.local();\nconst p = fm.joinPath(fm.documentsDirectory(), \"data.json\");\nfm.writeString(p, JSON.stringify({ ok: true }));"
        ),
        ScriptableAPIDocItem(
            id: "device",
            name: "Device",
            signature: "Device.batteryLevel()",
            summary: "获取系统版本、屏幕尺寸、深浅色外观、电量与充电状态等只读信息。",
            example: "const pct = Math.round(Device.batteryLevel() * 100);\nconst dark = Device.isUsingDarkAppearance();"
        ),
        ScriptableAPIDocItem(
            id: "alert-params",
            name: "Alert & args.queryParameters",
            signature: "new Alert() / args.queryParameters",
            summary: "在 Scriptable 内直接点击 ▶ 运行时弹出交互菜单；在桌面点击按钮时通过 queryParameters 接收参数。",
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
}
