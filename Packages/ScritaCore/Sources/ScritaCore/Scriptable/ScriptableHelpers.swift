import Foundation

public enum ScriptableURLBuilder {
    public static func sanitizedFilename(from name: String, mode: ExportFilenameMode) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? "ScritaWidget" : trimmed
        let invalidChars = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleaned = base.unicodeScalars.map { invalidChars.contains($0) ? "-" : String($0) }.joined()
        if mode == .original {
            return cleaned.hasSuffix(".js") ? cleaned : "\(cleaned).js"
        }
        let ascii = cleaned
            .applyingTransform(.toLatin, reverse: false)?
            .applyingTransform(.stripDiacritics, reverse: false) ?? cleaned
        let slug = ascii
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        let finalBase = slug.isEmpty ? "scrita-widget" : slug
        return "\(finalBase).js"
    }

    public static func scriptName(fromFilename filename: String) -> String {
        filename.hasSuffix(".js") ? String(filename.dropLast(3)) : filename
    }

    public static func buildURL(mode: ScriptableJumpMode, scriptName: String, openEditor: Bool = true) -> URL? {
        switch mode {
        case .add:
            return URL(string: "scriptable:///add")
        case .open:
            let encoded = encodePathSegment(scriptName)
            return URL(string: "scriptable:///open/\(encoded)")
        case .run:
            let encoded = encodePathSegment(scriptName)
            let query = openEditor ? "?openEditor=true" : ""
            return URL(string: "scriptable:///run/\(encoded)\(query)")
        }
    }

    private static func encodePathSegment(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#[]@!$&'()*+,;=")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

public enum ScriptableCodeExtractor {
    public static func extractJavaScript(from response: String) -> String? {
        let trimmed = response.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Prefer fenced js/javascript code blocks, then any fenced block.
        let pattern = #"```(?:javascript|js)?\s*\n([\s\S]*?)```"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
            let ns = trimmed as NSString
            let matches = regex.matches(in: trimmed, range: NSRange(location: 0, length: ns.length))
            if let last = matches.last, last.numberOfRanges >= 2 {
                let code = ns.substring(with: last.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !code.isEmpty { return code }
            }
        }

        // Heuristic: raw Scriptable code without markdown fences.
        if trimmed.contains("ListWidget") || trimmed.contains("Script.setWidget") {
            return trimmed
        }
        return nil
    }

    public static func diffSummary(oldCode: String, newCode: String) -> String {
        let oldLines = oldCode.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let newLines = newCode.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let oldSet = Set(oldLines)
        let newSet = Set(newLines)
        let added = newLines.filter { !oldSet.contains($0) }.count
        let removed = oldLines.filter { !newSet.contains($0) }.count
        return "+\(added) / -\(removed)"
    }
}

public enum ScriptablePromptBuilder {
    public static func systemPrompt(extra: String) -> String {
        var prompt = """
        You are Scrita, an expert iOS Scriptable widget engineer.
        Generate clean, directly runnable ES6 JavaScript for iOS Scriptable (`ListWidget` API).
        Rules:
        - Output a single ```javascript code block containing the complete script.
        - Use only Scriptable APIs: ListWidget, WidgetStack, WidgetText, WidgetImage, WidgetDate, WidgetSpacer, Color, Font, LinearGradient, Size, Point, Rect, Path, DrawContext, SFSymbol, Request, Device, DateFormatter, RelativeDateTimeFormatter, config.widgetFamily, args.widgetParameter, Script.setWidget, Script.complete.
        - Never use browser DOM APIs (document, window, fetch, canvas).
        - Support small, medium, large, and Lock Screen families gracefully via `config.widgetFamily`.
        - Wrap network calls in try/catch with sensible mock fallback data so the widget still renders offline.
        - Call `Script.setWidget(widget)` and `Script.complete()`.
        - Keep any explanation brief (1-2 short Chinese sentences).
        """
        let trimmedExtra = extra.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedExtra.isEmpty {
            prompt += "\nUser preferences:\n\(trimmedExtra)"
        }
        return prompt
    }

    public static func errorRepairPrompt(
        code: String,
        errorMessage: String,
        errorLine: Int?,
        family: WidgetFamily,
        recentLogs: [RuntimeLogEntry],
        includeLogs: Bool
    ) -> String {
        var text = "请修复当前 Scriptable 脚本的运行错误（目标尺寸：\(family.scriptableName)）：\n"
        if let line = errorLine {
            text += "错误（第 \(line) 行）：\(errorMessage)\n"
        } else {
            text += "错误：\(errorMessage)\n"
        }
        if includeLogs && !recentLogs.isEmpty {
            let logText = recentLogs.prefix(8).map { "[\($0.level.rawValue)] \($0.message)" }.joined(separator: "\n")
            text += "\n最近日志：\n\(logText)\n"
        }
        text += "\n当前代码：\n```javascript\n\(code)\n```"
        return text
    }
}

public enum WidgetTemplates {
    public static let serverMonitorCode = #"""
// Scrita · 服务器监控环
const param = (args.widgetParameter || "node=tokyo-01").trim();
const node = param.replace("node=", "").trim() || "tokyo-01";

let cpu = 42, mem = 68, ping = 18;
try {
  // 替换为真实 API 地址
  // const data = await new Request("https://api.example.com/metrics/" + node).loadJSON();
  // cpu = data.cpu ?? cpu; mem = data.mem ?? mem; ping = data.ping ?? ping;
  console.log("node=" + node + " cpu=" + cpu + "% mem=" + mem + "%");
} catch (e) {
  console.warn("fallback: " + e.message);
}

const family = config.widgetFamily || "medium";
const isLock = family.startsWith("accessory");
const w = new ListWidget();
w.setPadding(isLock ? 6 : 14, isLock ? 8 : 14, isLock ? 6 : 14, isLock ? 8 : 14);

if (!isLock) {
  const bg = new LinearGradient();
  bg.colors = [new Color("#141826"), new Color("#0D101B")];
  bg.locations = [0, 1];
  w.backgroundGradient = bg;
}

function addArc(path, cx, cy, r, pct) {
  const start = -Math.PI / 2;
  const end = start + Math.PI * 2 * Math.max(0.02, Math.min(1, pct));
  const steps = 40;
  for (let i = 0; i <= steps; i++) {
    const a = start + (end - start) * (i / steps);
    const p = new Point(cx + Math.cos(a) * r, cy + Math.sin(a) * r);
    if (i === 0) path.move(p); else path.addLine(p);
  }
}

function makeGauge(size, primaryHex) {
  const ctx = new DrawContext();
  ctx.size = new Size(size, size);
  ctx.opaque = false;
  const cx = size / 2, cy = size / 2;
  const r1 = size * 0.39, r2 = size * 0.27;

  ctx.setStrokeColor(new Color("#FFFFFF", 0.16));
  ctx.setLineWidth(size * 0.08);
  const bg1 = new Path(); bg1.addEllipse(new Rect(cx - r1, cy - r1, r1 * 2, r1 * 2));
  ctx.addPath(bg1); ctx.strokePath();

  const p1 = new Path(); addArc(p1, cx, cy, r1, cpu / 100);
  ctx.setStrokeColor(new Color(primaryHex));
  ctx.addPath(p1); ctx.strokePath();

  ctx.setStrokeColor(new Color("#FFFFFF", 0.16));
  ctx.setLineWidth(size * 0.068);
  const bg2 = new Path(); bg2.addEllipse(new Rect(cx - r2, cy - r2, r2 * 2, r2 * 2));
  ctx.addPath(bg2); ctx.strokePath();

  const p2 = new Path(); addArc(p2, cx, cy, r2, mem / 100);
  ctx.setStrokeColor(new Color("#38BDF8"));
  ctx.addPath(p2); ctx.strokePath();

  ctx.setFont(Font.boldSystemFont(size * 0.17));
  ctx.setTextColor(Color.white());
  ctx.setTextAlignedCenter();
  ctx.drawTextInRect(cpu + "%", new Rect(0, cy - size * 0.11, size, size * 0.24));
  return ctx.getImage();
}

const header = w.addStack();
header.centerAlignContent();
const dot = header.addImage(SFSymbol.named("circle.fill").image);
dot.imageSize = new Size(7, 7);
dot.tintColor = new Color("#30D158");
header.addSpacer(6);
const title = header.addText(node.toUpperCase());
title.font = Font.semiboldSystemFont(isLock ? 11 : 12);
title.textColor = new Color("#E5E7EB");
header.addSpacer();
const lat = header.addText(ping + "ms");
lat.font = Font.mediumMonospacedSystemFont(11);
lat.textColor = new Color("#30D158");

w.addSpacer(isLock ? 4 : 10);

if (family === "small") {
  const img = w.addImage(makeGauge(84, "#FF7452"));
  img.centerAlignImage();
  img.imageSize = new Size(80, 80);
} else {
  const body = w.addStack();
  body.centerAlignContent();
  const img = body.addImage(makeGauge(isLock ? 48 : 88, "#FF7452"));
  img.imageSize = new Size(isLock ? 44 : 84, isLock ? 44 : 84);
  body.addSpacer(14);
  const info = body.addStack();
  info.layoutVertically();
  info.spacing = isLock ? 2 : 6;
  const cpuLine = info.addText("CPU  " + cpu + "%");
  cpuLine.font = Font.semiboldMonospacedSystemFont(isLock ? 11 : 13);
  cpuLine.textColor = Color.white();
  const memLine = info.addText("MEM  " + mem + "%");
  memLine.font = Font.mediumMonospacedSystemFont(isLock ? 11 : 13);
  memLine.textColor = new Color("#38BDF8");
  if (!isLock) {
    const status = info.addText("ONLINE · 99.98%");
    status.font = Font.mediumSystemFont(11);
    status.textColor = new Color("#98989F");
  }
  body.addSpacer();
}

Script.setWidget(w);
Script.complete();
"""#

    public static let countdownCode = #"""
// Scrita · 考研倒数日
const targetLabel = args.widgetParameter || "2027-01";
const days = 68;
const progress = 0.74;

const w = new ListWidget();
w.setPadding(16, 16, 16, 16);
const bg = new LinearGradient();
bg.colors = [new Color("#0C192C"), new Color("#082F49")];
bg.locations = [0, 1];
w.backgroundGradient = bg;

const top = w.addStack();
top.centerAlignContent();
const title = top.addText("考研倒数日");
title.font = Font.semiboldSystemFont(13);
title.textColor = new Color("#E0F2FE");
top.addSpacer();
const badge = top.addText(targetLabel);
badge.font = Font.mediumMonospacedSystemFont(11);
badge.textColor = new Color("#38BDF8");

w.addSpacer(8);
const bigRow = w.addStack();
bigRow.bottomAlignContent();
const num = bigRow.addText(String(days));
num.font = Font.boldRoundedSystemFont(36);
num.textColor = Color.white();
bigRow.addSpacer(6);
const unit = bigRow.addText("天");
unit.font = Font.mediumSystemFont(13);
unit.textColor = new Color("#93C5FD");
bigRow.addSpacer();

w.addSpacer(8);
const barCtx = new DrawContext();
barCtx.size = new Size(260, 10);
barCtx.opaque = false;
barCtx.setFillColor(new Color("#FFFFFF", 0.18));
barCtx.fillRect(new Rect(0, 0, 260, 10));
barCtx.setFillColor(new Color("#38BDF8"));
barCtx.fillRect(new Rect(0, 0, Math.round(260 * progress), 10));
const barImg = w.addImage(barCtx.getImage());
barImg.cornerRadius = 5;
barImg.imageSize = new Size(260, 8);

w.addSpacer(4);
const sub = w.addText("已完成 " + Math.round(progress * 100) + "%");
sub.font = Font.regularSystemFont(11);
sub.textColor = new Color("#BAE6FD");

Script.setWidget(w);
Script.complete();
"""#

    public static let focusRingCode = #"""
// Scrita · 专注进度环
const done = 5, target = 8;
const pct = done / target;

const w = new ListWidget();
w.setPadding(14, 14, 14, 14);
const bg = new LinearGradient();
bg.colors = [new Color("#09261E"), new Color("#0F172A")];
bg.locations = [0, 1];
w.backgroundGradient = bg;

const ctx = new DrawContext();
ctx.size = new Size(92, 92);
ctx.opaque = false;
ctx.setStrokeColor(new Color("#FFFFFF", 0.16));
ctx.setLineWidth(8);
const ringBg = new Path(); ringBg.addEllipse(new Rect(10, 10, 72, 72));
ctx.addPath(ringBg); ctx.strokePath();

const ringFg = new Path();
const start = -Math.PI / 2, end = start + Math.PI * 2 * pct;
for (let i = 0; i <= 40; i++) {
  const a = start + (end - start) * (i / 40);
  const p = new Point(46 + Math.cos(a) * 36, 46 + Math.sin(a) * 36);
  if (i === 0) ringFg.move(p); else ringFg.addLine(p);
}
ctx.setStrokeColor(new Color("#30D158"));
ctx.addPath(ringFg); ctx.strokePath();

ctx.setFont(Font.boldSystemFont(16));
ctx.setTextColor(Color.white());
ctx.setTextAlignedCenter();
ctx.drawTextInRect(done + "/" + target, new Rect(0, 34, 92, 24));

const row = w.addStack();
row.centerAlignContent();
const img = row.addImage(ctx.getImage());
img.imageSize = new Size(80, 80);
row.addSpacer(14);
const col = row.addStack();
col.layoutVertically();
col.spacing = 4;
const t = col.addText("专注进度");
t.font = Font.semiboldSystemFont(14);
t.textColor = Color.white();
const d = col.addText("125 分钟");
d.font = Font.mediumMonospacedSystemFont(13);
d.textColor = new Color("#30D158");
const p = col.addText("单次 " + (args.widgetParameter || "25m"));
p.font = Font.regularSystemFont(11);
p.textColor = new Color("#9CA3AF");
row.addSpacer();

Script.setWidget(w);
Script.complete();
"""#

    public static let fxWeatherCode = #"""
// Scrita · 汇率与天气
const pair = args.widgetParameter || "CNY/JPY";
const rate = "21.38";
const delta = "+0.42%";
const temp = "12°C";

const w = new ListWidget();
w.setPadding(16, 16, 16, 16);
const bg = new LinearGradient();
bg.colors = [new Color("#1F1B18"), new Color("#11131A")];
bg.locations = [0, 1];
w.backgroundGradient = bg;

const header = w.addStack();
header.centerAlignContent();
const s1 = header.addText(pair);
s1.font = Font.semiboldSystemFont(12);
s1.textColor = new Color("#FCD34D");
header.addSpacer();
const sym = header.addImage(SFSymbol.named("cloud.sun.fill").image);
sym.imageSize = new Size(18, 18);
sym.tintColor = new Color("#FBBF24");

w.addSpacer(10);
const row = w.addStack();
row.bottomAlignContent();
const rText = row.addText(rate);
rText.font = Font.boldRoundedSystemFont(30);
rText.textColor = Color.white();
row.addSpacer(8);
const dText = row.addText(delta);
dText.font = Font.mediumMonospacedSystemFont(12);
dText.textColor = new Color("#30D158");
row.addSpacer();

w.addSpacer(8);
const footer = w.addStack();
const city = footer.addText("Tokyo · 多云");
city.font = Font.regularSystemFont(12);
city.textColor = new Color("#A1A1AA");
footer.addSpacer();
const t = footer.addText(temp);
t.font = Font.semiboldMonospacedSystemFont(13);
t.textColor = Color.white();

Script.setWidget(w);
Script.complete();
"""#

    public static var starterProjects: [WidgetProject] {
        [
            WidgetProject(
                name: "服务器监控环",
                category: "图表",
                code: serverMonitorCode,
                widgetParameter: "node=tokyo-01",
                preferredFamily: .medium,
                supportedFamilies: [.small, .medium, .large, .accessoryRectangular],
                versions: [
                    WidgetSnapshot(version: 2, source: .aiGenerated, note: "双环进度与参数切换", code: serverMonitorCode),
                    WidgetSnapshot(version: 1, source: .template, note: "模板初始化", code: serverMonitorCode)
                ],
                messages: [
                    ChatMessage(role: .user, text: "深色服务器监控，DrawContext 双环显示 CPU 和内存，支持参数切节点。"),
                    ChatMessage(role: .assistant, text: "已生成双环监控组件，支持 S / M / L 与锁屏预览。", snapshotVersion: 2, diffSummary: "+86 / -0")
                ]
            ),
            WidgetProject(
                name: "考研倒数日",
                category: "桌面",
                code: countdownCode,
                widgetParameter: "2027-01",
                preferredFamily: .medium,
                supportedFamilies: [.small, .medium],
                versions: [WidgetSnapshot(version: 1, source: .template, note: "模板初始化", code: countdownCode)]
            ),
            WidgetProject(
                name: "专注进度环",
                category: "锁屏",
                code: focusRingCode,
                widgetParameter: "25m",
                preferredFamily: .medium,
                supportedFamilies: [.small, .medium, .accessoryCircular],
                versions: [WidgetSnapshot(version: 1, source: .template, note: "模板初始化", code: focusRingCode)]
            ),
            WidgetProject(
                name: "汇率与天气",
                category: "数据",
                code: fxWeatherCode,
                widgetParameter: "CNY/JPY",
                preferredFamily: .medium,
                supportedFamilies: [.medium, .large],
                versions: [WidgetSnapshot(version: 1, source: .template, note: "模板初始化", code: fxWeatherCode)]
            )
        ]
    }
}
