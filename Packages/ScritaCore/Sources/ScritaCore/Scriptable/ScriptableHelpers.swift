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

        let pattern = #"```(?:javascript|js)?\s*\n([\s\S]*?)```"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
            let ns = trimmed as NSString
            let matches = regex.matches(in: trimmed, range: NSRange(location: 0, length: ns.length))
            if let last = matches.last, last.numberOfRanges >= 2 {
                let code = ns.substring(with: last.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !code.isEmpty { return code }
            }
        }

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
    public static func systemPrompt(
        extra: String,
        currentCode: String? = nil,
        targetFamily: WidgetFamily? = nil
    ) -> String {
        var prompt = """
        You are Scrita, an expert iOS Scriptable widget engineer.
        Generate clean, directly runnable ES6 JavaScript for iOS Scriptable (`ListWidget` API).
        Rules:
        - Output a single ```javascript code block containing the complete script.
        - Use only Scriptable APIs: ListWidget, WidgetStack, WidgetText, WidgetImage, WidgetDate, WidgetSpacer, Color, Font, LinearGradient, Size, Point, Rect, Path, DrawContext, SFSymbol, Request, FileManager, Keychain, Alert, Device, DateFormatter, RelativeDateTimeFormatter, config.widgetFamily, config.runsInWidget, args.widgetParameter, args.queryParameters, Script.name, Script.setWidget, Script.complete.
        - Never use browser DOM APIs (document, window, fetch, canvas).
        - Design modern visuals: rich multi-stop diagonal `LinearGradient` (`startPoint = new Point(0, 0)`, `endPoint = new Point(1, 1)`) on `ListWidget` with translucent frosted `WidgetStack` cards (`new Color("#FFFFFF", 0.14)`, `cornerRadius = 12`).
        - Always set `ctx.respectScreenScale = true` on every `DrawContext` for Retina sharpness.
        - Adapt cleanly to `small`, `medium`, `large`, and `accessory*` via `config.widgetFamily` (never hardcode widths > 125pt in `small`).
        - Make widgets interactive: add tappable `WidgetStack` pills with `stack.url = "scriptable:///run/" + encodeURIComponent(Script.name()) + "?action=..."`, handle `args.queryParameters`, and persist state with `FileManager.local()`.
        - Always support running directly inside the Scriptable app:
          ```javascript
          if (config.runsInWidget) {
            Script.setWidget(w);
          } else {
            // Show interactive Alert menu or preview directly when tapped Run in Scriptable app
            await w.presentMedium();
          }
          Script.complete();
          ```
        - Wrap network calls in try/catch with sensible mock fallback data so the widget still renders offline.
        - Keep any explanation brief (1-2 short Chinese sentences).
        """
        if let targetFamily {
            prompt += "\nCurrent preview family: \(targetFamily.scriptableName)"
        }
        let trimmedExtra = extra.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedExtra.isEmpty {
            prompt += "\nUser preferences:\n\(trimmedExtra)"
        }
        if let currentCode = currentCode?.trimmingCharacters(in: .whitespacesAndNewlines), !currentCode.isEmpty {
            prompt += "\nCurrent script in workspace (modify iteratively unless the user asks for a brand-new widget):\n```javascript\n\(currentCode.prefix(8000))\n```"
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
// Scrita · 服务器监控环 (多色渐变 · 点击切换节点 · 应用内菜单)
const fm = FileManager.local();
const statePath = fm.joinPath(fm.documentsDirectory(), "scrita_server_monitor.json");

const nodes = {
  "tokyo-01": { label: "TOKYO", cpu: 42, mem: 68, ping: 18, uptime: "99.98%" },
  "sgp-02": { label: "SGP", cpu: 64, mem: 53, ping: 34, uptime: "99.95%" },
  "usw-03": { label: "US-W", cpu: 28, mem: 47, ping: 112, uptime: "99.99%" }
};
const nodeKeys = Object.keys(nodes);

function loadState() {
  try {
    if (fm.fileExists(statePath)) return JSON.parse(fm.readString(statePath));
  } catch (e) {}
  return { node: "tokyo-01" };
}
function saveState(s) {
  try { fm.writeString(statePath, JSON.stringify(s)); } catch (e) {}
}

let state = loadState();
const qp = args.queryParameters || {};
if (qp.node && nodes[qp.node]) {
  state.node = qp.node;
  saveState(state);
} else if (args.widgetParameter) {
  const p = args.widgetParameter.replace("node=", "").trim().toLowerCase();
  if (nodes[p]) state.node = p;
}

if (!config.runsInWidget && !qp.node) {
  const alert = new Alert();
  alert.title = "服务器监控环";
  alert.message = "当前节点：" + (nodes[state.node]?.label || state.node);
  for (const k of nodeKeys) {
    alert.addAction("切换到 " + nodes[k].label);
  }
  alert.addAction("仅预览组件");
  alert.addCancelAction("关闭");
  const idx = await alert.presentSheet();
  if (idx >= 0 && idx < nodeKeys.length) {
    state.node = nodeKeys[idx];
    saveState(state);
  }
}

const activeKey = nodes[state.node] ? state.node : "tokyo-01";
const infoData = nodes[activeKey];
const family = config.widgetFamily || "medium";
const isLock = family.startsWith("accessory");
const isSmall = family === "small";
const isLarge = family === "large";
const scriptRunBase = "scriptable:///run/" + encodeURIComponent(Script.name());

const w = new ListWidget();
w.setPadding(isLock ? 6 : 14, isLock ? 8 : 14, isLock ? 6 : 14, isLock ? 8 : 14);
w.spacing = isLock ? 3 : 8;

if (!isLock) {
  const bg = new LinearGradient();
  bg.colors = [new Color("#4C1D95"), new Color("#312E81"), new Color("#0F172A")];
  bg.locations = [0, 0.48, 1];
  bg.startPoint = new Point(0, 0);
  bg.endPoint = new Point(1, 1);
  w.backgroundGradient = bg;
}

function addArc(path, cx, cy, r, pct) {
  const start = -Math.PI / 2;
  const end = start + Math.PI * 2 * Math.max(0.03, Math.min(1, pct));
  const steps = 44;
  for (let i = 0; i <= steps; i++) {
    const a = start + (end - start) * (i / steps);
    const pt = new Point(cx + Math.cos(a) * r, cy + Math.sin(a) * r);
    if (i === 0) path.move(pt); else path.addLine(pt);
  }
}

function makeGauge(size) {
  const ctx = new DrawContext();
  ctx.size = new Size(size, size);
  ctx.opaque = false;
  ctx.respectScreenScale = true;
  const cx = size / 2, cy = size / 2;
  const r1 = size * 0.39, r2 = size * 0.27;

  ctx.setStrokeColor(new Color("#FFFFFF", 0.16));
  ctx.setLineWidth(size * 0.085);
  const bg1 = new Path();
  bg1.addEllipse(new Rect(cx - r1, cy - r1, r1 * 2, r1 * 2));
  ctx.addPath(bg1);
  ctx.strokePath();

  const p1 = new Path();
  addArc(p1, cx, cy, r1, infoData.cpu / 100);
  ctx.setStrokeColor(new Color("#FB7185"));
  ctx.addPath(p1);
  ctx.strokePath();

  ctx.setStrokeColor(new Color("#FFFFFF", 0.16));
  ctx.setLineWidth(size * 0.07);
  const bg2 = new Path();
  bg2.addEllipse(new Rect(cx - r2, cy - r2, r2 * 2, r2 * 2));
  ctx.addPath(bg2);
  ctx.strokePath();

  const p2 = new Path();
  addArc(p2, cx, cy, r2, infoData.mem / 100);
  ctx.setStrokeColor(new Color("#38BDF8"));
  ctx.addPath(p2);
  ctx.strokePath();

  ctx.setFont(Font.boldRoundedSystemFont(size * 0.18));
  ctx.setTextColor(Color.white());
  ctx.setTextAlignedCenter();
  ctx.drawTextInRect(infoData.cpu + "%", new Rect(0, cy - size * 0.11, size, size * 0.24));
  return ctx.getImage();
}

const header = w.addStack();
header.centerAlignContent();
const dot = header.addImage(SFSymbol.named("circle.fill").image);
dot.imageSize = new Size(7, 7);
dot.tintColor = new Color("#34D399");
header.addSpacer(6);
const title = header.addText(infoData.label);
title.font = Font.semiboldSystemFont(isLock ? 11 : 12);
title.textColor = new Color("#F8FAFC");
header.addSpacer();
const lat = header.addText(infoData.ping + "ms");
lat.font = Font.semiboldMonospacedSystemFont(11);
lat.textColor = new Color("#6EE7B7");

if (isSmall) {
  const gauge = w.addImage(makeGauge(86));
  gauge.centerAlignImage();
  gauge.imageSize = new Size(80, 80);
  const foot = w.addStack();
  foot.centerAlignContent();
  foot.addSpacer();
  const nextKey = nodeKeys[(nodeKeys.indexOf(activeKey) + 1) % nodeKeys.length];
  foot.url = scriptRunBase + "?node=" + nextKey;
  foot.setPadding(3, 10, 3, 10);
  foot.cornerRadius = 9;
  foot.backgroundColor = new Color("#FFFFFF", 0.16);
  const ft = foot.addText("MEM " + infoData.mem + "% ›");
  ft.font = Font.mediumMonospacedSystemFont(10);
  ft.textColor = Color.white();
  foot.addSpacer();
} else {
  const body = w.addStack();
  body.centerAlignContent();
  const img = body.addImage(makeGauge(isLock ? 46 : 86));
  img.imageSize = new Size(isLock ? 44 : 82, isLock ? 44 : 82);
  body.addSpacer(14);

  const info = body.addStack();
  info.layoutVertically();
  info.spacing = isLock ? 2 : 5;
  const cpuLine = info.addText("CPU  " + infoData.cpu + "%");
  cpuLine.font = Font.semiboldMonospacedSystemFont(isLock ? 11 : 13);
  cpuLine.textColor = new Color("#FDA4AF");
  const memLine = info.addText("MEM  " + infoData.mem + "%");
  memLine.font = Font.semiboldMonospacedSystemFont(isLock ? 11 : 13);
  memLine.textColor = new Color("#7DD3FC");
  if (!isLock) {
    const up = info.addText("ONLINE · " + infoData.uptime);
    up.font = Font.mediumSystemFont(10);
    up.textColor = new Color("#CBD5E1");
  }
  body.addSpacer();

  if (!isLock) {
    const pills = w.addStack();
    pills.spacing = 6;
    for (const k of nodeKeys) {
      const active = k === activeKey;
      const chip = pills.addStack();
      chip.url = scriptRunBase + "?node=" + k;
      chip.setPadding(4, 10, 4, 10);
      chip.cornerRadius = 9;
      chip.backgroundColor = new Color("#FFFFFF", active ? 0.3 : 0.1);
      const t = chip.addText(nodes[k].label);
      t.font = Font.semiboldSystemFont(10);
      t.textColor = active ? Color.white() : new Color("#CBD5E1");
    }
    pills.addSpacer();
  }

  if (isLarge) {
    w.addSpacer(6);
    const panel = w.addStack();
    panel.layoutVertically();
    panel.spacing = 6;
    panel.setPadding(12, 12, 12, 12);
    panel.cornerRadius = 14;
    panel.backgroundColor = new Color("#FFFFFF", 0.1);
    const ph = panel.addText("集群负载概况");
    ph.font = Font.semiboldSystemFont(12);
    ph.textColor = new Color("#E2E8F0");
    for (const k of nodeKeys) {
      const r = panel.addStack();
      r.centerAlignContent();
      const n1 = r.addText(nodes[k].label);
      n1.font = Font.mediumMonospacedSystemFont(11);
      n1.textColor = Color.white();
      r.addSpacer();
      const n2 = r.addText("CPU " + nodes[k].cpu + "% · " + nodes[k].ping + "ms");
      n2.font = Font.regularMonospacedSystemFont(11);
      n2.textColor = new Color("#CBD5E1");
    }
  }
}

if (config.runsInWidget) {
  Script.setWidget(w);
} else {
  if (isSmall) await w.presentSmall();
  else if (isLarge) await w.presentLarge();
  else await w.presentMedium();
}
Script.complete();
"""#

    public static let countdownCode = #"""
// Scrita · 流光倒数日 (日落渐变 · 实时天数计算 · 点击切换目标)
const fm = FileManager.local();
const statePath = fm.joinPath(fm.documentsDirectory(), "scrita_countdown.json");

const presets = [
  { title: "新年目标", date: "2027-01-01", start: "2026-01-01" },
  { title: "春假旅行", date: "2027-03-20", start: "2026-10-01" },
  { title: "项目上线", date: "2027-02-15", start: "2026-11-01" }
];

function loadState() {
  try {
    if (fm.fileExists(statePath)) return JSON.parse(fm.readString(statePath));
  } catch (e) {}
  return { index: 0, customTitle: "", customDate: "" };
}
function saveState(s) {
  try { fm.writeString(statePath, JSON.stringify(s)); } catch (e) {}
}

let state = loadState();
const qp = args.queryParameters || {};
if (qp.preset === "next") {
  state.customTitle = "";
  state.customDate = "";
  state.index = (state.index + 1) % presets.length;
  saveState(state);
}

if (!config.runsInWidget && !qp.preset) {
  const alert = new Alert();
  alert.title = "流光倒数日";
  alert.message = "可自定义标题和目标日期（YYYY-MM-DD）";
  const cur = presets[state.index % presets.length];
  alert.addTextField("标题", state.customTitle || cur.title);
  alert.addTextField("YYYY-MM-DD", state.customDate || cur.date);
  alert.addAction("保存并预览");
  alert.addAction("切换下一预设");
  alert.addCancelAction("仅预览");
  const idx = await alert.presentAlert();
  if (idx === 0) {
    state.customTitle = alert.textFieldValue(0).trim();
    state.customDate = alert.textFieldValue(1).trim();
    saveState(state);
  } else if (idx === 1) {
    state.customTitle = "";
    state.customDate = "";
    state.index = (state.index + 1) % presets.length;
    saveState(state);
  }
}

const activePreset = presets[state.index % presets.length];
const label = state.customTitle || activePreset.title;
const targetStr = state.customDate || args.widgetParameter || activePreset.date;
const targetDate = new Date(targetStr + "T00:00:00");
const startDate = new Date(activePreset.start + "T00:00:00");
const now = new Date();
const msDay = 86400000;
const days = Math.max(0, Math.ceil((targetDate.getTime() - now.getTime()) / msDay));
const totalSpan = Math.max(msDay, targetDate.getTime() - startDate.getTime());
const rawPct = (now.getTime() - startDate.getTime()) / totalSpan;
const progress = Math.max(0.06, Math.min(1, isNaN(rawPct) ? 0.68 : rawPct));

const family = config.widgetFamily || "medium";
const isSmall = family === "small";
const isLock = family.startsWith("accessory");
const barW = isSmall ? 120 : 280;
const runURL = "scriptable:///run/" + encodeURIComponent(Script.name()) + "?preset=next";

const w = new ListWidget();
w.setPadding(isLock ? 6 : 16, isLock ? 8 : 16, isLock ? 6 : 16, isLock ? 8 : 16);
w.spacing = isLock ? 3 : 8;

if (!isLock) {
  const bg = new LinearGradient();
  bg.colors = [new Color("#F97316"), new Color("#E11D48"), new Color("#581C87")];
  bg.locations = [0, 0.5, 1];
  bg.startPoint = new Point(0, 0);
  bg.endPoint = new Point(1, 1);
  w.backgroundGradient = bg;
}

const top = w.addStack();
top.centerAlignContent();
const title = top.addText(label);
title.font = Font.semiboldSystemFont(isLock ? 11 : 13);
title.textColor = new Color("#FFF7ED");
top.addSpacer();

if (!isSmall && !isLock) {
  const pill = top.addStack();
  pill.url = runURL;
  pill.setPadding(3, 9, 3, 9);
  pill.cornerRadius = 9;
  pill.backgroundColor = new Color("#FFFFFF", 0.22);
  const pt = pill.addText(targetStr + " ›");
  pt.font = Font.semiboldMonospacedSystemFont(10);
  pt.textColor = Color.white();
}

const bigRow = w.addStack();
bigRow.bottomAlignContent();
const num = bigRow.addText(String(days));
num.font = Font.boldRoundedSystemFont(isLock ? 24 : (isSmall ? 34 : 42));
num.textColor = Color.white();
bigRow.addSpacer(6);
const unit = bigRow.addText("天");
unit.font = Font.semiboldSystemFont(isLock ? 11 : 14);
unit.textColor = new Color("#FFE4E6");
bigRow.addSpacer();

const barCtx = new DrawContext();
barCtx.size = new Size(barW, 10);
barCtx.opaque = false;
barCtx.respectScreenScale = true;
barCtx.setFillColor(new Color("#FFFFFF", 0.25));
const track = new Path();
track.addRoundedRect(new Rect(0, 0, barW, 10), 5, 5);
barCtx.addPath(track);
barCtx.fillPath();

barCtx.setFillColor(Color.white());
const fill = new Path();
fill.addRoundedRect(new Rect(0, 0, Math.max(12, Math.round(barW * progress)), 10), 5, 5);
barCtx.addPath(fill);
barCtx.fillPath();

const barImg = w.addImage(barCtx.getImage());
barImg.imageSize = new Size(barW, 8);

const subRow = w.addStack();
subRow.centerAlignContent();
const sub = subRow.addText("进度 " + Math.round(progress * 100) + "%");
sub.font = Font.mediumSystemFont(11);
sub.textColor = new Color("#FFEDD5");
subRow.addSpacer();
if (isSmall && !isLock) {
  subRow.url = runURL;
  const sw = subRow.addText("切换 ›");
  sw.font = Font.mediumSystemFont(10);
  sw.textColor = Color.white();
}

if (config.runsInWidget) {
  Script.setWidget(w);
} else {
  if (isSmall) await w.presentSmall();
  else await w.presentMedium();
}
Script.complete();
"""#

    public static let focusRingCode = #"""
// Scrita · 专注进度环 (翡翠渐变 · +1 / 重置点击交互 · 状态持久化)
const fm = FileManager.local();
const statePath = fm.joinPath(fm.documentsDirectory(), "scrita_focus_ring.json");

function loadState() {
  try {
    if (fm.fileExists(statePath)) return JSON.parse(fm.readString(statePath));
  } catch (e) {}
  return { done: 5, target: 8, minutes: 25 };
}
function saveState(s) {
  try { fm.writeString(statePath, JSON.stringify(s)); } catch (e) {}
}

let state = loadState();
const qp = args.queryParameters || {};
if (qp.action === "inc") {
  state.done = Math.min(state.target + 4, state.done + 1);
  saveState(state);
} else if (qp.action === "reset") {
  state.done = 0;
  saveState(state);
}

if (!config.runsInWidget && !qp.action) {
  const alert = new Alert();
  alert.title = "专注进度环";
  alert.message = "今日已完成 " + state.done + " / " + state.target + " 个番茄钟";
  alert.addAction("+1 完成一次专注");
  alert.addDestructiveAction("重置今日进度");
  alert.addCancelAction("仅预览");
  const idx = await alert.presentSheet();
  if (idx === 0) { state.done += 1; saveState(state); }
  else if (idx === 1) { state.done = 0; saveState(state); }
}

const pct = Math.max(0.02, Math.min(1, state.done / Math.max(1, state.target)));
const family = config.widgetFamily || "medium";
const isSmall = family === "small";
const isLock = family.startsWith("accessory");
const runBase = "scriptable:///run/" + encodeURIComponent(Script.name());

const w = new ListWidget();
w.setPadding(isLock ? 6 : 14, isLock ? 8 : 14, isLock ? 6 : 14, isLock ? 8 : 14);
w.spacing = 6;

if (!isLock) {
  const bg = new LinearGradient();
  bg.colors = [new Color("#059669"), new Color("#0D9488"), new Color("#0F172A")];
  bg.locations = [0, 0.45, 1];
  bg.startPoint = new Point(0, 0);
  bg.endPoint = new Point(1, 1);
  w.backgroundGradient = bg;
}

const ringSize = isLock ? 46 : (isSmall ? 82 : 88);
const ctx = new DrawContext();
ctx.size = new Size(ringSize, ringSize);
ctx.opaque = false;
ctx.respectScreenScale = true;
const lw = ringSize * 0.1;
const r = (ringSize - lw) * 0.46;
const cx = ringSize / 2, cy = ringSize / 2;

ctx.setStrokeColor(new Color("#FFFFFF", 0.22));
ctx.setLineWidth(lw);
const ringBg = new Path();
ringBg.addEllipse(new Rect(cx - r, cy - r, r * 2, r * 2));
ctx.addPath(ringBg);
ctx.strokePath();

const ringFg = new Path();
const start = -Math.PI / 2, end = start + Math.PI * 2 * pct;
for (let i = 0; i <= 44; i++) {
  const a = start + (end - start) * (i / 44);
  const p = new Point(cx + Math.cos(a) * r, cy + Math.sin(a) * r);
  if (i === 0) ringFg.move(p); else ringFg.addLine(p);
}
ctx.setStrokeColor(new Color("#A7F3D0"));
ctx.addPath(ringFg);
ctx.strokePath();

ctx.setFont(Font.boldRoundedSystemFont(ringSize * 0.2));
ctx.setTextColor(Color.white());
ctx.setTextAlignedCenter();
ctx.drawTextInRect(state.done + "/" + state.target, new Rect(0, cy - ringSize * 0.12, ringSize, ringSize * 0.26));

if (isSmall || family === "accessoryCircular") {
  const img = w.addImage(ctx.getImage());
  img.centerAlignImage();
  img.imageSize = new Size(ringSize - 4, ringSize - 4);
  if (!isLock) {
    const btn = w.addStack();
    btn.url = runBase + "?action=inc";
    btn.setPadding(4, 12, 4, 12);
    btn.cornerRadius = 10;
    btn.backgroundColor = new Color("#FFFFFF", 0.22);
    btn.addSpacer();
    const bt = btn.addText("+1 专注");
    bt.font = Font.semiboldSystemFont(11);
    bt.textColor = Color.white();
    btn.addSpacer();
  }
} else {
  const row = w.addStack();
  row.centerAlignContent();
  const img = row.addImage(ctx.getImage());
  img.imageSize = new Size(isLock ? 44 : 84, isLock ? 44 : 84);
  row.addSpacer(14);

  const col = row.addStack();
  col.layoutVertically();
  col.spacing = 4;
  const t = col.addText("专注进度");
  t.font = Font.semiboldSystemFont(isLock ? 12 : 14);
  t.textColor = Color.white();
  const d = col.addText((state.done * state.minutes) + " 分钟");
  d.font = Font.semiboldMonospacedSystemFont(isLock ? 12 : 14);
  d.textColor = new Color("#A7F3D0");

  if (!isLock) {
    col.addSpacer(4);
    const actions = col.addStack();
    actions.spacing = 6;

    const incBtn = actions.addStack();
    incBtn.url = runBase + "?action=inc";
    incBtn.setPadding(5, 11, 5, 11);
    incBtn.cornerRadius = 10;
    incBtn.backgroundColor = new Color("#FFFFFF", 0.26);
    const incText = incBtn.addText("+1 专注");
    incText.font = Font.semiboldSystemFont(11);
    incText.textColor = Color.white();

    const rstBtn = actions.addStack();
    rstBtn.url = runBase + "?action=reset";
    rstBtn.setPadding(5, 10, 5, 10);
    rstBtn.cornerRadius = 10;
    rstBtn.backgroundColor = new Color("#FFFFFF", 0.12);
    const rstText = rstBtn.addText("重置");
    rstText.font = Font.mediumSystemFont(11);
    rstText.textColor = new Color("#D1FAE5");
  }
  row.addSpacer();
}

if (config.runsInWidget) {
  Script.setWidget(w);
} else {
  if (isSmall) await w.presentSmall();
  else await w.presentMedium();
}
Script.complete();
"""#

    public static let fxWeatherCode = #"""
// Scrita · 汇率与天气 (蓝紫极光渐变 · 真实接口 + 离线回退 · 点击切换币种)
const fm = FileManager.local();
const statePath = fm.joinPath(fm.documentsDirectory(), "scrita_fx_weather.json");
const pairs = ["CNY/JPY", "USD/CNY", "EUR/CNY"];
const fallbackRates = { "CNY/JPY": "21.38", "USD/CNY": "7.24", "EUR/CNY": "7.82" };

function loadState() {
  try {
    if (fm.fileExists(statePath)) return JSON.parse(fm.readString(statePath));
  } catch (e) {}
  return { pair: "CNY/JPY" };
}
function saveState(s) {
  try { fm.writeString(statePath, JSON.stringify(s)); } catch (e) {}
}

let state = loadState();
const qp = args.queryParameters || {};
if (qp.pair && pairs.includes(qp.pair)) {
  state.pair = qp.pair;
  saveState(state);
} else if (args.widgetParameter && pairs.includes(args.widgetParameter.trim().toUpperCase())) {
  state.pair = args.widgetParameter.trim().toUpperCase();
}

if (!config.runsInWidget && !qp.pair) {
  const alert = new Alert();
  alert.title = "汇率与天气";
  alert.message = "选择显示币种";
  for (const p of pairs) alert.addAction(p);
  alert.addCancelAction("仅预览");
  const idx = await alert.presentSheet();
  if (idx >= 0 && idx < pairs.length) {
    state.pair = pairs[idx];
    saveState(state);
  }
}

const pair = state.pair;
const [base, quote] = pair.split("/");
let rate = fallbackRates[pair] || "21.38";
let temp = "14°C";
let weatherLabel = "Tokyo · 晴朗";

try {
  const fxReq = new Request("https://open.er-api.com/v6/latest/" + base);
  fxReq.timeoutInterval = 4;
  const fxData = await fxReq.loadJSON();
  if (fxData && fxData.rates && fxData.rates[quote]) {
    rate = Number(fxData.rates[quote]).toFixed(2);
  }
} catch (e) {
  console.warn("FX fallback: " + e.message);
}

try {
  const wReq = new Request("https://api.open-meteo.com/v1/forecast?latitude=35.68&longitude=139.77&current=temperature_2m");
  wReq.timeoutInterval = 4;
  const wData = await wReq.loadJSON();
  if (wData && wData.current && typeof wData.current.temperature_2m === "number") {
    temp = Math.round(wData.current.temperature_2m) + "°C";
    weatherLabel = "Tokyo · 实时";
  }
} catch (e) {
  console.warn("Weather fallback: " + e.message);
}

const nextPair = pairs[(pairs.indexOf(pair) + 1) % pairs.length];
const runURL = "scriptable:///run/" + encodeURIComponent(Script.name()) + "?pair=" + encodeURIComponent(nextPair);
const family = config.widgetFamily || "medium";
const isSmall = family === "small";

const w = new ListWidget();
w.setPadding(16, 16, 16, 16);
w.spacing = 10;

const bg = new LinearGradient();
bg.colors = [new Color("#0284C7"), new Color("#4F46E5"), new Color("#312E81")];
bg.locations = [0, 0.52, 1];
bg.startPoint = new Point(0, 0);
bg.endPoint = new Point(1, 1);
w.backgroundGradient = bg;

const header = w.addStack();
header.centerAlignContent();
const chip = header.addStack();
chip.url = runURL;
chip.setPadding(4, 10, 4, 10);
chip.cornerRadius = 9;
chip.backgroundColor = new Color("#FFFFFF", 0.22);
const s1 = chip.addText(pair + " ›");
s1.font = Font.semiboldMonospacedSystemFont(11);
s1.textColor = Color.white();
header.addSpacer();
const sym = header.addImage(SFSymbol.named("cloud.sun.fill").image);
sym.imageSize = new Size(20, 20);
sym.tintColor = new Color("#FDE047");

const rRow = w.addStack();
rRow.bottomAlignContent();
const rText = rRow.addText(rate);
rText.font = Font.boldRoundedSystemFont(isSmall ? 30 : 38);
rText.textColor = Color.white();
rRow.addSpacer(8);
if (!isSmall) {
  const tag = rRow.addText(quote);
  tag.font = Font.mediumMonospacedSystemFont(13);
  tag.textColor = new Color("#BAE6FD");
}
rRow.addSpacer();

const footer = w.addStack();
footer.centerAlignContent();
footer.setPadding(6, 10, 6, 10);
footer.cornerRadius = 10;
footer.backgroundColor = new Color("#FFFFFF", 0.14);
const city = footer.addText(weatherLabel);
city.font = Font.mediumSystemFont(11);
city.textColor = new Color("#E0F2FE");
footer.addSpacer();
const t = footer.addText(temp);
t.font = Font.semiboldMonospacedSystemFont(12);
t.textColor = Color.white();

if (config.runsInWidget) {
  Script.setWidget(w);
} else {
  if (isSmall) await w.presentSmall();
  else await w.presentMedium();
}
Script.complete();
"""#

    public static let habitTrackerCode = #"""
// Scrita · 霓虹习惯打卡 (粉紫渐变 · 点击直接打卡 · 每日自动记录)
const fm = FileManager.local();
const statePath = fm.joinPath(fm.documentsDirectory(), "scrita_habits.json");
const df = new DateFormatter();
df.dateFormat = "yyyy-MM-dd";
const today = df.string(new Date());

const items = [
  { name: "饮水", icon: "drop.fill" },
  { name: "运动", icon: "figure.run" },
  { name: "阅读", icon: "book.fill" }
];

function loadState() {
  try {
    if (fm.fileExists(statePath)) {
      const s = JSON.parse(fm.readString(statePath));
      if (s.date === today) return s;
    }
  } catch (e) {}
  return { date: today, done: [true, false, false] };
}
function saveState(s) {
  try { fm.writeString(statePath, JSON.stringify(s)); } catch (e) {}
}

let state = loadState();
const qp = args.queryParameters || {};
if (qp.toggle !== undefined) {
  const i = Number(qp.toggle);
  if (!isNaN(i) && i >= 0 && i < items.length) {
    state.done[i] = !state.done[i];
    saveState(state);
  }
}

if (!config.runsInWidget && qp.toggle === undefined) {
  const alert = new Alert();
  alert.title = "霓虹习惯打卡";
  alert.message = "点击切换今日状态";
  items.forEach((it, i) => {
    alert.addAction((state.done[i] ? "✓ " : "○ ") + it.name);
  });
  alert.addCancelAction("仅预览");
  const idx = await alert.presentSheet();
  if (idx >= 0 && idx < items.length) {
    state.done[idx] = !state.done[idx];
    saveState(state);
  }
}

const doneCount = state.done.filter(Boolean).length;
const runBase = "scriptable:///run/" + encodeURIComponent(Script.name());
const w = new ListWidget();
w.setPadding(16, 16, 16, 16);
w.spacing = 12;

const bg = new LinearGradient();
bg.colors = [new Color("#EC4899"), new Color("#8B5CF6"), new Color("#1E3A8A")];
bg.locations = [0, 0.5, 1];
bg.startPoint = new Point(0, 0);
bg.endPoint = new Point(1, 1);
w.backgroundGradient = bg;

const header = w.addStack();
header.centerAlignContent();
const hTitle = header.addText("今日习惯");
hTitle.font = Font.semiboldSystemFont(14);
hTitle.textColor = Color.white();
header.addSpacer();
const badge = header.addStack();
badge.setPadding(3, 9, 3, 9);
badge.cornerRadius = 9;
badge.backgroundColor = new Color("#FFFFFF", 0.24);
const bt = badge.addText(doneCount + " / " + items.length);
bt.font = Font.boldMonospacedSystemFont(11);
bt.textColor = Color.white();

const row = w.addStack();
row.spacing = 8;
items.forEach((it, i) => {
  const active = !!state.done[i];
  const card = row.addStack();
  card.layoutVertically();
  card.centerAlignContent();
  card.spacing = 6;
  card.url = runBase + "?toggle=" + i;
  card.setPadding(12, 8, 12, 8);
  card.cornerRadius = 14;
  card.backgroundColor = new Color("#FFFFFF", active ? 0.3 : 0.12);

  const ic = card.addImage(SFSymbol.named(active ? "checkmark.circle.fill" : it.icon).image);
  ic.imageSize = new Size(20, 20);
  ic.tintColor = active ? new Color("#A7F3D0") : Color.white();

  const lb = card.addText(it.name);
  lb.font = Font.semiboldSystemFont(12);
  lb.textColor = Color.white();
});

if (config.runsInWidget) {
  Script.setWidget(w);
} else {
  if (config.widgetFamily === "small") await w.presentSmall();
  else await w.presentMedium();
}
Script.complete();
"""#

    public static let auroraCalendarCode = #"""
// Scrita · 极光日程日历 (暖橙紫渐变 · 年度进度 · 切换视图)
const fm = FileManager.local();
const statePath = fm.joinPath(fm.documentsDirectory(), "scrita_aurora_cal.json");
const quotes = [
  "保持节奏，稳步推进。",
  "今天完成一个小目标。",
  "代码和设计都贵在克制。"
];

function loadState() {
  try {
    if (fm.fileExists(statePath)) return JSON.parse(fm.readString(statePath));
  } catch (e) {}
  return { qIndex: 0 };
}
function saveState(s) {
  try { fm.writeString(statePath, JSON.stringify(s)); } catch (e) {}
}

let state = loadState();
const qp = args.queryParameters || {};
if (qp.action === "next") {
  state.qIndex = (state.qIndex + 1) % quotes.length;
  saveState(state);
}

if (!config.runsInWidget && !qp.action) {
  const alert = new Alert();
  alert.title = "极光日程日历";
  alert.message = quotes[state.qIndex % quotes.length];
  alert.addAction("切换下一句");
  alert.addCancelAction("仅预览");
  const idx = await alert.presentSheet();
  if (idx === 0) {
    state.qIndex = (state.qIndex + 1) % quotes.length;
    saveState(state);
  }
}

const now = new Date();
const weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"];
const month = now.getMonth() + 1;
const day = now.getDate();
const yearStart = new Date(now.getFullYear(), 0, 1);
const yearEnd = new Date(now.getFullYear() + 1, 0, 1);
const yearPct = Math.round(((now.getTime() - yearStart.getTime()) / (yearEnd.getTime() - yearStart.getTime())) * 100);
const runURL = "scriptable:///run/" + encodeURIComponent(Script.name()) + "?action=next";

const w = new ListWidget();
w.setPadding(16, 16, 16, 16);
w.spacing = 10;

const bg = new LinearGradient();
bg.colors = [new Color("#F59E0B"), new Color("#EA580C"), new Color("#581C87")];
bg.locations = [0, 0.48, 1];
bg.startPoint = new Point(0, 0);
bg.endPoint = new Point(1, 1);
w.backgroundGradient = bg;

const top = w.addStack();
top.centerAlignContent();
const dateCol = top.addStack();
dateCol.layoutVertically();
dateCol.spacing = 2;
const mLine = dateCol.addText(now.getFullYear() + "年" + month + "月 · " + weekdays[now.getDay()]);
mLine.font = Font.semiboldSystemFont(12);
mLine.textColor = new Color("#FEF3C7");
const dLine = dateCol.addText(String(day));
dLine.font = Font.boldRoundedSystemFont(42);
dLine.textColor = Color.white();

top.addSpacer();
const pill = top.addStack();
pill.url = runURL;
pill.setPadding(6, 11, 6, 11);
pill.cornerRadius = 11;
pill.backgroundColor = new Color("#FFFFFF", 0.22);
const pt = pill.addText("今年 " + yearPct + "%");
pt.font = Font.semiboldMonospacedSystemFont(11);
pt.textColor = Color.white();

const quoteCard = w.addStack();
quoteCard.url = runURL;
quoteCard.setPadding(8, 12, 8, 12);
quoteCard.cornerRadius = 12;
quoteCard.backgroundColor = new Color("#FFFFFF", 0.14);
const qt = quoteCard.addText(quotes[state.qIndex % quotes.length]);
qt.font = Font.mediumSystemFont(12);
qt.textColor = Color.white();
quoteCard.addSpacer();

if (config.runsInWidget) {
  Script.setWidget(w);
} else {
  if (config.widgetFamily === "small") await w.presentSmall();
  else await w.presentMedium();
}
Script.complete();
"""#

    public static let githubHeatmapCode = #"""
// Scrita · GitHub 热力矩阵 (翡翠黑金渐变 · 14x7 DrawContext 热力图 · 点击切主题)
const fm = FileManager.local();
const statePath = fm.joinPath(fm.documentsDirectory(), "scrita_gh_heatmap.json");
const palettes = [
  { name: "翡翠", bg: ["#065F46", "#0F766E", "#090D16"], cells: ["#FFFFFF22", "#34D39955", "#10B981AA", "#34D399", "#A7F3D0"] },
  { name: "极光", bg: ["#4C1D95", "#312E81", "#090D16"], cells: ["#FFFFFF22", "#818CF866", "#A78BFA", "#E879F9", "#F5D0FE"] }
];

function loadState() {
  try {
    if (fm.fileExists(statePath)) return JSON.parse(fm.readString(statePath));
  } catch (e) {}
  return { user: "liueggy", palette: 0 };
}
function saveState(s) {
  try { fm.writeString(statePath, JSON.stringify(s)); } catch (e) {}
}

let state = loadState();
const qp = args.queryParameters || {};
if (qp.action === "theme") {
  state.palette = (state.palette + 1) % palettes.length;
  saveState(state);
} else if (args.widgetParameter && args.widgetParameter.trim()) {
  state.user = args.widgetParameter.trim();
}

if (!config.runsInWidget && !qp.action) {
  const alert = new Alert();
  alert.title = "GitHub 热力矩阵";
  alert.message = "输入用户名或切换配色";
  alert.addTextField("GitHub 用户名", state.user);
  alert.addAction("保存并预览");
  alert.addAction("切换热力配色");
  alert.addCancelAction("仅预览");
  const idx = await alert.presentAlert();
  if (idx === 0) {
    const val = alert.textFieldValue(0).trim();
    if (val) state.user = val;
    saveState(state);
  } else if (idx === 1) {
    state.palette = (state.palette + 1) % palettes.length;
    saveState(state);
  }
}

let totalCommits = 186;
try {
  const req = new Request("https://api.github.com/users/" + encodeURIComponent(state.user) + "/events/public?per_page=30");
  req.timeoutInterval = 4;
  req.headers = { "User-Agent": "Scrita-Widget" };
  const events = await req.loadJSON();
  if (Array.isArray(events)) {
    totalCommits = Math.max(events.length * 4, 24);
  }
} catch (e) {
  console.warn("GH offline fallback");
}

const pal = palettes[state.palette % palettes.length];
const family = config.widgetFamily || "medium";
const isSmall = family === "small";
const isLock = family.startsWith("accessory");
const cols = isSmall ? 8 : 16;
const rows = 5;
const runURL = "scriptable:///run/" + encodeURIComponent(Script.name()) + "?action=theme";

const w = new ListWidget();
w.setPadding(isLock ? 6 : 14, isLock ? 8 : 14, isLock ? 6 : 14, isLock ? 8 : 14);
w.spacing = isLock ? 4 : 8;

if (!isLock) {
  const bg = new LinearGradient();
  bg.colors = pal.bg.map(h => new Color(h));
  bg.locations = [0, 0.5, 1];
  bg.startPoint = new Point(0, 0);
  bg.endPoint = new Point(1, 1);
  w.backgroundGradient = bg;
}

const header = w.addStack();
header.centerAlignContent();
const ic = header.addImage(SFSymbol.named("circle.grid.3x3.fill").image);
ic.imageSize = new Size(14, 14);
ic.tintColor = new Color("#A7F3D0");
header.addSpacer(6);
const userText = header.addText("@" + state.user);
userText.font = Font.semiboldMonospacedSystemFont(isLock ? 11 : 12);
userText.textColor = Color.white();
header.addSpacer();

if (!isSmall && !isLock) {
  const btn = header.addStack();
  btn.url = runURL;
  btn.setPadding(3, 8, 3, 8);
  btn.cornerRadius = 8;
  btn.backgroundColor = new Color("#FFFFFF", 0.2);
  const bt = btn.addText(pal.name + " ›");
  bt.font = Font.mediumSystemFont(10);
  bt.textColor = Color.white();
}

const cell = isSmall ? 11 : 12;
const gap = isSmall ? 4 : 5;
const canvasW = cols * (cell + gap) - gap;
const canvasH = rows * (cell + gap) - gap;
const ctx = new DrawContext();
ctx.size = new Size(canvasW, canvasH);
ctx.opaque = false;
ctx.respectScreenScale = true;

let seed = 0;
for (let i = 0; i < state.user.length; i++) seed += state.user.charCodeAt(i) * (i + 7);
for (let c = 0; c < cols; c++) {
  for (let r = 0; r < rows; r++) {
    const hash = Math.abs((seed + c * 31 + r * 17 + c * r * 13) % 11);
    const level = hash < 2 ? 0 : hash < 5 ? 1 : hash < 8 ? 2 : hash < 10 ? 3 : 4;
    const hexAlpha = pal.cells[level];
    const hex = hexAlpha.slice(0, 7);
    const alpha = hexAlpha.length === 9 ? parseInt(hexAlpha.slice(7, 9), 16) / 255 : 1;
    ctx.setFillColor(new Color(hex, alpha));
    const p = new Path();
    p.addRoundedRect(new Rect(c * (cell + gap), r * (cell + gap), cell, cell), 3, 3);
    ctx.addPath(p);
    ctx.fillPath();
  }
}

const img = w.addImage(ctx.getImage());
img.imageSize = new Size(canvasW, canvasH);
if (isSmall) img.centerAlignImage();

const footer = w.addStack();
footer.centerAlignContent();
const stat = footer.addText(totalCommits + " 次贡献");
stat.font = Font.semiboldMonospacedSystemFont(11);
stat.textColor = new Color("#E2E8F0");
footer.addSpacer();
if (!isLock) {
  const hint = footer.addText("近 " + (cols * rows) + " 天");
  hint.font = Font.regularSystemFont(10);
  hint.textColor = new Color("#94A3B8");
}

if (config.runsInWidget) {
  Script.setWidget(w);
} else {
  if (isSmall) await w.presentSmall();
  else if (family === "large") await w.presentLarge();
  else await w.presentMedium();
}
Script.complete();
"""#

    public static let batteryDashboardCode = #"""
// Scrita · 设备电量仪表盘 (钛蓝暗夜渐变 · 实时电量弧形表 · 点击切换详情)
const fm = FileManager.local();
const statePath = fm.joinPath(fm.documentsDirectory(), "scrita_battery_dash.json");

function loadState() {
  try {
    if (fm.fileExists(statePath)) return JSON.parse(fm.readString(statePath));
  } catch (e) {}
  return { mode: "summary" };
}
function saveState(s) {
  try { fm.writeString(statePath, JSON.stringify(s)); } catch (e) {}
}

let state = loadState();
const qp = args.queryParameters || {};
if (qp.mode === "toggle") {
  state.mode = state.mode === "summary" ? "detail" : "summary";
  saveState(state);
}

if (!config.runsInWidget && !qp.mode) {
  const alert = new Alert();
  alert.title = "设备电量仪表盘";
  alert.message = "当前电量：" + Math.round(Device.batteryLevel() * 100) + "%";
  alert.addAction("切换摘要 / 详情视图");
  alert.addCancelAction("仅预览");
  if ((await alert.presentSheet()) === 0) {
    state.mode = state.mode === "summary" ? "detail" : "summary";
    saveState(state);
  }
}

const pct = Math.max(0.05, Math.min(1, Device.batteryLevel()));
const pctInt = Math.round(pct * 100);
const charging = Device.isCharging();
const ringHex = charging ? "#34D399" : (pctInt <= 20 ? "#FB7185" : "#38BDF8");
const family = config.widgetFamily || "medium";
const isSmall = family === "small";
const isLock = family.startsWith("accessory");
const runURL = "scriptable:///run/" + encodeURIComponent(Script.name()) + "?mode=toggle";

const w = new ListWidget();
w.setPadding(isLock ? 6 : 14, isLock ? 8 : 14, isLock ? 6 : 14, isLock ? 8 : 14);
w.spacing = 6;

if (!isLock) {
  const bg = new LinearGradient();
  bg.colors = [new Color("#3730A3"), new Color("#1E293B"), new Color("#090D16")];
  bg.locations = [0, 0.52, 1];
  bg.startPoint = new Point(0, 0);
  bg.endPoint = new Point(1, 1);
  w.backgroundGradient = bg;
}

const size = isLock ? 48 : (isSmall ? 84 : 92);
const ctx = new DrawContext();
ctx.size = new Size(size, size);
ctx.opaque = false;
ctx.respectScreenScale = true;
const lw = size * 0.1;
const r = (size - lw) * 0.45;
const cx = size / 2, cy = size / 2;

ctx.setStrokeColor(new Color("#FFFFFF", 0.16));
ctx.setLineWidth(lw);
const track = new Path();
track.addEllipse(new Rect(cx - r, cy - r, r * 2, r * 2));
ctx.addPath(track);
ctx.strokePath();

ctx.setStrokeColor(new Color(ringHex));
const arc = new Path();
arc.addArc(new Point(cx, cy), r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * pct, false);
ctx.addPath(arc);
ctx.strokePath();

ctx.setFont(Font.boldRoundedSystemFont(size * 0.22));
ctx.setTextColor(Color.white());
ctx.setTextAlignedCenter();
ctx.drawTextInRect(pctInt + "%", new Rect(0, cy - size * 0.13, size, size * 0.28));

if (isSmall || family === "accessoryCircular") {
  const g = w.addImage(ctx.getImage());
  g.centerAlignImage();
  g.imageSize = new Size(size - 2, size - 2);
  if (!isLock) {
    const lbl = w.addText(charging ? "正在充电" : Device.name());
    lbl.font = Font.mediumSystemFont(11);
    lbl.textColor = new Color("#CBD5E1");
    lbl.centerAlignText();
  }
} else {
  const row = w.addStack();
  row.centerAlignContent();
  const img = row.addImage(ctx.getImage());
  img.imageSize = new Size(isLock ? 44 : 88, isLock ? 44 : 88);
  row.addSpacer(14);

  const info = row.addStack();
  info.layoutVertically();
  info.spacing = 4;

  const titleRow = info.addStack();
  titleRow.centerAlignContent();
  const title = titleRow.addText(Device.model());
  title.font = Font.semiboldSystemFont(14);
  title.textColor = Color.white();
  if (!isLock) {
    titleRow.addSpacer(8);
    const pill = titleRow.addStack();
    pill.url = runURL;
    pill.setPadding(2, 8, 2, 8);
    pill.cornerRadius = 8;
    pill.backgroundColor = new Color("#FFFFFF", 0.18);
    const pt = pill.addText(state.mode === "detail" ? "详情 ›" : "摘要 ›");
    pt.font = Font.mediumSystemFont(10);
    pt.textColor = Color.white();
  }

  const statusText = info.addText(charging ? "充电中 · 电源已连接" : "电池供电 · 状态良好");
  statusText.font = Font.mediumSystemFont(11);
  statusText.textColor = new Color(ringHex);

  if (state.mode === "detail" && !isLock) {
    const sz = Device.screenSize();
    const d1 = info.addText("iOS " + Device.systemVersion() + " · " + Math.round(sz.width) + "×" + Math.round(sz.height));
    d1.font = Font.regularMonospacedSystemFont(11);
    d1.textColor = new Color("#CBD5E1");
  } else if (!isLock) {
    const d2 = info.addText("iOS " + Device.systemVersion() + " · " + Device.locale());
    d2.font = Font.regularMonospacedSystemFont(11);
    d2.textColor = new Color("#94A3B8");
  }
  row.addSpacer();
}

if (config.runsInWidget) {
  Script.setWidget(w);
} else {
  if (isSmall) await w.presentSmall();
  else await w.presentMedium();
}
Script.complete();
"""#

    public static var allTemplates: [WidgetProject] {
        [
            WidgetProject(
                name: "服务器监控环",
                category: "图表",
                code: serverMonitorCode,
                widgetParameter: "node=tokyo-01",
                preferredFamily: .medium,
                supportedFamilies: [.small, .medium, .large, .accessoryRectangular],
                versions: [
                    WidgetSnapshot(version: 2, source: .template, note: "多色渐变与交互节点切换", code: serverMonitorCode)
                ],
                messages: [
                    ChatMessage(role: .user, text: "做一个紫蓝渐变的服务器监控环，支持点击切换节点和 Scriptable 内运行菜单。"),
                    ChatMessage(role: .assistant, text: "已生成多色渐变监控组件，支持预览页点击切节点与 S / M / L / 锁屏自适应。", snapshotVersion: 2, diffSummary: "+142 / -0")
                ]
            ),
            WidgetProject(
                name: "流光倒数日",
                category: "桌面",
                code: countdownCode,
                widgetParameter: "2027-01-01",
                preferredFamily: .medium,
                supportedFamilies: [.small, .medium, .accessoryRectangular],
                versions: [WidgetSnapshot(version: 1, source: .template, note: "日落渐变与自定义日期弹窗", code: countdownCode)]
            ),
            WidgetProject(
                name: "专注进度环",
                category: "锁屏",
                code: focusRingCode,
                widgetParameter: "",
                preferredFamily: .medium,
                supportedFamilies: [.small, .medium, .accessoryCircular],
                versions: [WidgetSnapshot(version: 1, source: .template, note: "翡翠渐变与 +1 交互打卡", code: focusRingCode)]
            ),
            WidgetProject(
                name: "汇率与天气",
                category: "数据",
                code: fxWeatherCode,
                widgetParameter: "CNY/JPY",
                preferredFamily: .medium,
                supportedFamilies: [.small, .medium],
                versions: [WidgetSnapshot(version: 1, source: .template, note: "蓝紫渐变与实时汇率天气", code: fxWeatherCode)]
            ),
            WidgetProject(
                name: "霓虹习惯打卡",
                category: "桌面",
                code: habitTrackerCode,
                widgetParameter: "",
                preferredFamily: .medium,
                supportedFamilies: [.medium],
                versions: [WidgetSnapshot(version: 1, source: .template, note: "粉紫渐变与点击每日打卡", code: habitTrackerCode)]
            ),
            WidgetProject(
                name: "极光日程日历",
                category: "数据",
                code: auroraCalendarCode,
                widgetParameter: "",
                preferredFamily: .medium,
                supportedFamilies: [.small, .medium],
                versions: [WidgetSnapshot(version: 1, source: .template, note: "暖橙紫渐变与年度进度", code: auroraCalendarCode)]
            ),
            WidgetProject(
                name: "GitHub 热力矩阵",
                category: "图表",
                code: githubHeatmapCode,
                widgetParameter: "liueggy",
                preferredFamily: .medium,
                supportedFamilies: [.small, .medium, .large],
                versions: [WidgetSnapshot(version: 1, source: .template, note: "DrawContext 16×5 热力矩阵", code: githubHeatmapCode)]
            ),
            WidgetProject(
                name: "设备电量仪表盘",
                category: "工具",
                code: batteryDashboardCode,
                widgetParameter: "",
                preferredFamily: .medium,
                supportedFamilies: [.small, .medium, .accessoryCircular],
                versions: [WidgetSnapshot(version: 1, source: .template, note: "钛蓝弧形电量仪表盘", code: batteryDashboardCode)]
            )
        ]
    }

    public static var starterProjects: [WidgetProject] {
        Array(allTemplates.prefix(4))
    }

    public static func upgradedCode(forLegacyProjectNamed name: String) -> String? {
        switch name {
        case "服务器监控环": return serverMonitorCode
        case "考研倒数日", "流光倒数日": return countdownCode
        case "专注进度环": return focusRingCode
        case "汇率与天气": return fxWeatherCode
        default: return nil
        }
    }
}
