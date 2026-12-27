import Foundation

/// Flat, gradient-free widget templates ("Nothing × Paper"): monochrome surfaces,
/// one red accent, dot-matrix numerals. All templates share a compact kit prelude.
public enum WidgetTemplates {
    /// Shared prelude: theme tokens, 5×7 dot-matrix font, dot bars, menu/state helpers.
    public static let kit = #"""
// ── Scrita kit · Nothing × Paper ──
const T = {
  bg: Color.dynamic(new Color("#F4F1EA"), new Color("#0B0B0B")),
  fg: Color.dynamic(new Color("#141414"), new Color("#F5F5F2")),
  dim: Color.dynamic(new Color("#9A958A"), new Color("#6E6E6A")),
  line: Color.dynamic(new Color("#DDD8CC"), new Color("#2A2A2A")),
  red: new Color("#D71921")
};
const GL = "0123456789:.%-/ ABCDEFGHIJKLMNOPQRSTUVWXYZ";
const GH = "3E5149453E00427F400042615149462141454B311814127F1027454545393C4A49493001710905033649494936064949291E0036360000006060000023130864620808080808201008040200000000007C1211127C7F494949363E414141227F4141221C7F494949417F090909013E4149497A7F0808087F00417F41002040413F017F081422417F404040407F020C027F7F0408107F3E4141413E7F090909063E4151215E7F09192946464949493101017F01013F4040403F1F2040201F3F4038403F631408146307087008076151494543";
const fam = config.widgetFamily || "medium";
const isLock = fam.startsWith("accessory");
const isSmall = fam === "small";
const run = "scriptable:///run/" + encodeURIComponent(Script.name());
const fm = FileManager.local();
function load(name, def) {
  try { const p = fm.joinPath(fm.documentsDirectory(), name); if (fm.fileExists(p)) return JSON.parse(fm.readString(p)); } catch (e) {}
  return def;
}
function save(name, v) { try { fm.writeString(fm.joinPath(fm.documentsDirectory(), name), JSON.stringify(v)); } catch (e) {} }
function glyph(ch) {
  const o = Math.max(0, GL.indexOf(ch)) * 10;
  return [0, 1, 2, 3, 4].map(k => parseInt(GH.substr(o + k * 2, 2), 16));
}
function canvas(w, h) {
  const c = new DrawContext();
  c.size = new Size(w, h); c.opaque = false; c.respectScreenScale = true;
  return c;
}
function dotText(s, d, color) {
  s = String(s).toUpperCase();
  const c = canvas(Math.max(1, s.length * 6 - 1) * d, 7 * d);
  c.setFillColor(color || T.fg);
  for (let i = 0; i < s.length; i++) {
    glyph(s[i]).forEach((col, x) => {
      for (let y = 0; y < 7; y++) if ((col >> y) & 1) c.fillEllipse(new Rect((i * 6 + x) * d + d * 0.1, y * d + d * 0.1, d * 0.8, d * 0.8));
    });
  }
  return c.getImage();
}
function big(st, s, d, color) {
  s = String(s);
  const im = st.addImage(dotText(s, d, color));
  im.imageSize = new Size((s.length * 6 - 1) * d, 7 * d);
  if (im.leftAlignImage) im.leftAlignImage();
  return im;
}
function dotBar(v, n, d, on, off) {
  const c = canvas(n * d, d);
  const k = Math.round(Math.max(0, Math.min(1, v)) * n);
  for (let i = 0; i < n; i++) { c.setFillColor(i < k ? on : off); c.fillEllipse(new Rect(i * d + d * 0.1, d * 0.1, d * 0.8, d * 0.8)); }
  return c.getImage();
}
function label(st, s, size, color) {
  const t = st.addText(String(s));
  t.font = Font.semiboldMonospacedSystemFont(size || 9);
  t.textColor = color || T.dim;
  t.lineLimit = 1;
  return t;
}
function header(w, left, right, url) {
  const h = w.addStack();
  h.centerAlignContent();
  label(h, left, 9, T.dim);
  h.addSpacer();
  if (right) label(h, right, 9, T.red);
  if (url) h.url = url;
  return h;
}
function meter(w, name, v, n, d, shown) {
  const r = w.addStack();
  r.centerAlignContent(); r.spacing = 8;
  label(r, name, 9, T.dim);
  r.addSpacer();
  const im = r.addImage(dotBar(v, n, d, T.fg, T.line));
  im.imageSize = new Size(n * d, d);
  label(r, shown || Math.round(v * 100) + "%", 9, T.fg);
  return r;
}
function newWidget() {
  const w = new ListWidget();
  w.backgroundColor = T.bg;
  w.refreshAfterDate = new Date(Date.now() + 15 * 60 * 1000);
  w.setPadding(isLock ? 4 : 14, isLock ? 6 : 14, isLock ? 4 : 14, isLock ? 6 : 14);
  w.spacing = 6;
  return w;
}
async function menu(title, msg, items) {
  const a = new Alert();
  a.title = title; a.message = msg;
  items.forEach(i => a.addAction(i));
  a.addCancelAction("取消");
  return await a.presentSheet();
}
function lockSummary(w, title, value, detail, compact, url, percent) {
  const round = fam === "accessoryCircular", inline = fam === "accessoryInline";
  w.backgroundColor = Color.clear();
  w.addAccessoryWidgetBackground = round;
  w.spacing = inline ? 0 : 2;
  const inset = inline ? 0 : (round ? 6 : 4);
  w.setPadding(inset, inset, inset, inset);
  if (url) w.url = url;
  let content = w;
  if (round && Number.isFinite(percent) && typeof w.addProgress === "function") {
    const ring = w.addProgress(Math.max(0, Math.min(100, percent)), {
      style: "circular", progressColor: T.fg, trackColor: T.line, thickness: 3.5
    });
    ring.size = new Size(64, 64);
    if (typeof ring.addText === "function") content = ring;
  }
  function line(text, size, opacity) {
    const t = label(content, text, size, T.fg);
    t.minimumScaleFactor = 0.75;
    t.textOpacity = opacity;
    if (round || inline) t.centerAlignText();
  }
  if (inline) {
    const words = Array.from(String(title).trim());
    const shortTitle = words.length > 10 ? words.slice(0, 9).join("") + "…" : words.join("");
    line(shortTitle + " · " + value, 13, 1);
  } else if (round) {
    line(compact, 10, 0.78);
    line(value, String(value).length > 5 ? 13 : (content === w ? 17 : 15), 1);
  } else {
    line(title, 11, 0.8);
    line(value, 20, 1);
    line(detail, 10, 0.8);
  }
}
async function show(w) {
  if (config.runsInWidget) Script.setWidget(w);
  else if (fam === "accessoryCircular" && w.presentAccessoryCircular) await w.presentAccessoryCircular();
  else if (fam === "accessoryRectangular" && w.presentAccessoryRectangular) await w.presentAccessoryRectangular();
  else if (fam === "accessoryInline" && w.presentAccessoryInline) await w.presentAccessoryInline();
  else if (isSmall) await w.presentSmall();
  else if (fam === "large") await w.presentLarge();
  else await w.presentMedium();
  Script.complete();
}
const qp = args.queryParameters || {};
// ── end kit ──

"""#

    /// Kit with the theme tokens swapped for a fixed preset (system preset keeps adaptive colors).
    public static func themedKit(_ theme: ThemePreset) -> String {
        if theme.isSystem { return kit }
        guard let start = kit.range(of: "const T = {"),
              let end = kit.range(of: "\n};\n", range: start.upperBound..<kit.endIndex) else { return kit }
        var out = kit
        out.replaceSubrange(start.lowerBound..<end.upperBound, with: theme.jsSnippet + "\n")
        return out
    }

    /// 0-token local theme switcher: swaps the `const T = { ... };` block or fallback `backgroundColor`.
    public static func replaceThemeBlock(in code: String, with preset: ThemePreset) -> String {
        let replacementBlock: String
        if preset.isSystem {
            replacementBlock = """
            const T = {
              bg: Color.dynamic(new Color("#F4F1EA"), new Color("#0B0B0B")),
              fg: Color.dynamic(new Color("#141414"), new Color("#F5F5F2")),
              dim: Color.dynamic(new Color("#9A958A"), new Color("#6E6E6A")),
              line: Color.dynamic(new Color("#DDD8CC"), new Color("#2A2A2A")),
              red: new Color("#D71921")
            };
            """
        } else {
            replacementBlock = preset.jsSnippet
        }

        if let start = code.range(of: "const T = {"),
           let end = code.range(of: "\n};", range: start.upperBound..<code.endIndex) {
            var out = code
            out.replaceSubrange(start.lowerBound..<end.upperBound, with: replacementBlock)
            return out
        }

        let bgPattern = #"([A-Za-z_$][A-Za-z0-9_$]*\.backgroundColor\s*=\s*)[^;\n]+;"#
        if let regex = try? NSRegularExpression(pattern: bgPattern),
           let match = regex.firstMatch(in: code, range: NSRange(location: 0, length: (code as NSString).length)),
           match.numberOfRanges >= 2 {
            let ns = code as NSString
            let prefix = ns.substring(with: match.range(at: 1))
            let colorExpr = preset.isSystem
                ? "Color.dynamic(new Color(\"#F4F1EA\"), new Color(\"#0B0B0B\"))"
                : "new Color(\"\(preset.background)\")"
            return ns.replacingCharacters(in: match.range, with: "\(prefix)\(colorExpr);")
        }

        return replacementBlock + "\n" + code
    }

    public static let serverMonitorCode = kit + #"""
// 服务器监控 · 点击标题切换节点
const nodes = {
  tokyo: { n: "TOKYO", cpu: 42, mem: 68, ping: 18 },
  sgp: { n: "SGP", cpu: 64, mem: 53, ping: 34 },
  usw: { n: "US-W", cpu: 28, mem: 47, ping: 112 }
};
const keys = Object.keys(nodes);
const st = load("scrita_monitor.json", { node: "tokyo" });
const param = (args.widgetParameter || "").replace("node=", "").trim();
if (st.param !== param) { if (Object.prototype.hasOwnProperty.call(nodes, param)) st.node = param; st.param = param; }
if (Object.prototype.hasOwnProperty.call(nodes, qp.node)) st.node = qp.node;
if (!config.runsInWidget && !qp.node) {
  const i = await menu("服务器监控", "当前节点 " + nodes[st.node].n, keys.map(k => "切换到 " + nodes[k].n));
  if (i >= 0 && i < keys.length) st.node = keys[i];
}
save("scrita_monitor.json", st);
const d = nodes[st.node];
const next = keys[(keys.indexOf(st.node) + 1) % keys.length];
const w = newWidget();
if (isLock) {
  lockSummary(w, d.n, d.ping + "ms", "CPU " + d.cpu + "%  MEM " + d.mem + "%", d.n, run + "?node=" + next);
} else {
  header(w, "NODE / " + d.n, "ONLINE", run + "?node=" + next);
  w.addSpacer();
  big(w, d.ping + "MS", isSmall ? 4 : 6, d.ping > 100 ? T.red : T.fg);
  w.addSpacer();
  const n = isSmall ? 8 : 18, dd = isSmall ? 6 : 9;
  meter(w, "CPU", d.cpu / 100, n, dd);
  meter(w, "MEM", d.mem / 100, n, dd);
}
await show(w);
"""#

    public static let countdownCode = kit + #"""
// 倒数日 · 参数 YYYY-MM-DD · 应用内可修改
const st = load("scrita_countdown.json", { date: "2027-01-01", title: "COUNTDOWN" });
const p = (args.widgetParameter || "").trim();
if (st.param !== p) { if (/^\d{4}-\d{2}-\d{2}$/.test(p)) st.date = p; st.param = p; }
if (/^\d{4}-\d{2}-\d{2}$/.test(qp.date || "")) st.date = qp.date;
if (!config.runsInWidget && !qp.date) {
  const a = new Alert();
  a.title = "倒数日"; a.message = "目标日期 " + st.date;
  a.addTextField("YYYY-MM-DD", st.date);
  a.addAction("保存"); a.addCancelAction("仅预览");
  if ((await a.presentAlert()) === 0 && /^\d{4}-\d{2}-\d{2}$/.test(a.textFieldValue(0))) st.date = a.textFieldValue(0);
}
save("scrita_countdown.json", st);
const target = new Date(st.date + "T00:00:00");
const days = Math.max(0, Math.ceil((target - new Date()) / 86400000));
const w = newWidget();
if (isLock) {
  lockSummary(w, st.title, days + "天", st.date, "倒数", run);
} else {
  header(w, st.title, st.date, run + "?date=" + st.date);
  w.addSpacer();
  big(w, days, isSmall ? 5 : 8, days <= 7 ? T.red : T.fg);
  label(w, "DAYS LEFT", 10, T.dim);
  w.addSpacer();
  const im = w.addImage(dotBar(1 - Math.min(days, 365) / 365, isSmall ? 14 : 28, isSmall ? 7 : 9, T.fg, T.line));
  im.imageSize = new Size((isSmall ? 14 : 28) * (isSmall ? 7 : 9), isSmall ? 7 : 9);
}
await show(w);
"""#

    public static let focusRingCode = kit + #"""
// 专注计数 · iOS 17 原生点击 +1 / URL 回退 · 点阵环
const goal = 8;
const today = new Date().toISOString().slice(0, 10);
let st = load("scrita_focus.json", { day: today, n: 0 });
if (st.day !== today) st = { day: today, n: 0 };
const act = (args.widgetAction && args.widgetAction.id) || "";
if (qp.action === "inc" || act === "inc") st.n += 1;
if (qp.action === "reset" || act === "reset") st.n = 0;
if (!config.runsInWidget && !qp.action && !act) {
  const i = await menu("专注计数", "今日 " + st.n + " / " + goal, ["+1", "清零"]);
  if (i === 0) st.n += 1; else if (i === 1) st.n = 0;
}
save("scrita_focus.json", st);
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
const w = newWidget();
if (isLock) {
  lockSummary(w, "今日专注", st.n + "/" + goal, "点按记录一次专注", "专注", run + "?action=inc", st.n / goal * 100);
} else {
  header(w, "FOCUS", st.day.slice(5), run + "?action=inc");
  const row = w.addStack();
  row.centerAlignContent(); row.spacing = 14;
  const s = isSmall ? 84 : 96;
  const im = row.addImage(ring(st.n / goal, s, 24, 6));
  im.imageSize = new Size(s, s);
  const col = row.addStack();
  col.layoutVertically(); col.spacing = 4;
  big(col, st.n, isSmall ? 4 : 6, T.fg);
  label(col, "OF " + goal + " SESSIONS", 9, T.dim);
  if (!isSmall) {
    const b = col.addStack();
    b.setPadding(4, 10, 4, 10); b.cornerRadius = 8; b.backgroundColor = T.red;
    if (typeof b.setAction === "function") b.setAction("+1", { id: "inc" });
    b.url = run + "?action=inc";
    const t = b.addText("+1"); t.font = Font.boldMonospacedSystemFont(11); t.textColor = Color.white();
  }
}
await show(w);
"""#

    public static let fxWeatherCode = kit + #"""
// 汇率 · 参数 CNY/JPY · 离线回退 · 点击切换币种
const pairs = ["CNY/JPY", "USD/CNY", "EUR/CNY", "GBP/CNY"];
const fallback = { "CNY/JPY": 20.84, "USD/CNY": 7.21, "EUR/CNY": 7.83, "GBP/CNY": 9.12 };
const st = load("scrita_fx.json", { pair: "CNY/JPY" });
const p = (args.widgetParameter || "").trim().toUpperCase();
if (st.param !== p) { if (pairs.includes(p)) st.pair = p; st.param = p; }
if (pairs.includes(qp.pair)) st.pair = qp.pair;
if (!config.runsInWidget && !qp.pair) {
  const i = await menu("汇率", "当前 " + st.pair, pairs);
  if (i >= 0 && i < pairs.length) st.pair = pairs[i];
}
save("scrita_fx.json", st);
const [from, to] = st.pair.split("/");
let rate = fallback[st.pair], live = false;
try {
  const r = new Request("https://open.er-api.com/v6/latest/" + from);
  r.timeoutInterval = 6;
  const j = await r.loadJSON();
  if (j && j.rates && j.rates[to]) { rate = j.rates[to]; live = true; }
} catch (e) {}
const hist = [0.992, 0.996, 1.001, 0.998, 1.004, 1.002, 1].map(x => rate * x);
const next = pairs[(pairs.indexOf(st.pair) + 1) % pairs.length];
const w = newWidget();
if (isLock) {
  lockSummary(w, st.pair, rate.toFixed(2), live ? "实时汇率" : "离线示例", to, run + "?pair=" + encodeURIComponent(next));
} else {
  header(w, st.pair, live ? "LIVE" : "OFFLINE", run + "?pair=" + encodeURIComponent(next));
  w.addSpacer();
  big(w, rate.toFixed(2), isSmall ? 4 : 7, T.fg);
  w.addSpacer();
  const W = isSmall ? 110 : 240, H = 26;
  const c = canvas(W, H);
  const lo = Math.min(...hist), hi = Math.max(...hist), bw = W / hist.length;
  hist.forEach((v, i) => {
    const h = 6 + ((v - lo) / (hi - lo || 1)) * (H - 6);
    c.setFillColor(i === hist.length - 1 ? T.red : T.line);
    c.fillRect(new Rect(i * bw + 2, H - h, bw - 4, h));
  });
  const im = w.addImage(c.getImage());
  im.imageSize = new Size(W, H);
  if (im.leftAlignImage) im.leftAlignImage();
}
await show(w);
"""#

    public static let habitTrackerCode = kit + #"""
// 习惯打卡 · 点击某行今日打卡
const habits = ["RUN", "READ", "SLEEP"];
const day = Math.floor(Date.now() / 86400000);
const st = load("scrita_habits.json", {});
habits.forEach(h => { if (!Array.isArray(st[h])) st[h] = []; });
function toggle(h) { const i = st[h].indexOf(day); if (i >= 0) st[h].splice(i, 1); else st[h].push(day); }
if (habits.includes(qp.toggle)) toggle(qp.toggle);
if (!config.runsInWidget && !qp.toggle) {
  const i = await menu("习惯打卡", "今日打卡 / 取消", habits);
  if (i >= 0 && i < habits.length) toggle(habits[i]);
}
save("scrita_habits.json", st);
function week(h, d) {
  const c = canvas(7 * d * 1.6, d);
  for (let i = 0; i < 7; i++) {
    const done = st[h].includes(day - 6 + i);
    c.setFillColor(done ? (i === 6 ? T.red : T.fg) : T.line);
    c.fillEllipse(new Rect(i * d * 1.6 + d * 0.05, d * 0.05, d * 0.9, d * 0.9));
  }
  return c.getImage();
}
const w = newWidget();
const doneToday = habits.filter(h => st[h].includes(day)).length;
if (isLock) {
  lockSummary(w, "今日习惯", doneToday + "/" + habits.length, "点按选择打卡项目", "打卡", run, doneToday / habits.length * 100);
} else {
  header(w, "HABITS / 7D", doneToday + "/" + habits.length, null);
  w.addSpacer();
  habits.forEach(h => {
    const r = w.addStack();
    r.centerAlignContent(); r.url = run + "?toggle=" + h;
    label(r, h, 10, st[h].includes(day) ? T.fg : T.dim);
    r.addSpacer();
    const im = r.addImage(week(h, isSmall ? 9 : 12));
    im.imageSize = new Size(7 * (isSmall ? 9 : 12) * 1.6, isSmall ? 9 : 12);
  });
  w.addSpacer();
}
await show(w);
"""#

    public static let auroraCalendarCode = kit + #"""
// 年度进度 · 点阵日历 · 应用内切换 年/月
const st = load("scrita_year.json", { mode: "year" });
if (qp.mode === "year" || qp.mode === "month") st.mode = qp.mode;
if (!config.runsInWidget && !qp.mode) {
  const i = await menu("年度进度", "当前 " + st.mode, ["年视图", "月视图"]);
  if (i === 0) st.mode = "year"; else if (i === 1) st.mode = "month";
}
save("scrita_year.json", st);
const now = new Date();
const y = now.getFullYear();
const startY = new Date(y, 0, 1);
const dayOfYear = Math.floor((now - startY) / 86400000);
const totalY = (y % 4 === 0 && (y % 100 !== 0 || y % 400 === 0)) ? 366 : 365;
const dim = new Date(y, now.getMonth() + 1, 0).getDate();
const pct = st.mode === "year" ? (dayOfYear + 1) / totalY : now.getDate() / dim;
const w = newWidget();
if (isLock) {
  lockSummary(w, st.mode === "year" ? y + " 年进度" : "本月进度", Math.round(pct * 100) + "%", "点按切换年 / 月", st.mode === "year" ? "年度" : "本月", run + "?mode=" + (st.mode === "year" ? "month" : "year"), pct * 100);
} else {
  header(w, st.mode === "year" ? String(y) : y + "." + (now.getMonth() + 1), Math.round(pct * 100) + "%", run + "?mode=" + (st.mode === "year" ? "month" : "year"));
  w.addSpacer();
  if (st.mode === "year" && !isSmall) {
    const d = fam === "large" ? 6 : 5, cols = Math.ceil(totalY / 7);
    const c = canvas(cols * d, 7 * d);
    for (let i = 0; i < totalY; i++) {
      c.setFillColor(i === dayOfYear ? T.red : (i < dayOfYear ? T.fg : T.line));
      c.fillEllipse(new Rect(Math.floor(i / 7) * d + d * 0.1, (i % 7) * d + d * 0.1, d * 0.8, d * 0.8));
    }
    const im = w.addImage(c.getImage());
    im.imageSize = new Size(cols * d, 7 * d);
    if (im.leftAlignImage) im.leftAlignImage();
  } else {
    big(w, Math.round(pct * 100) + "%", isSmall ? 5 : 7, T.fg);
    w.addSpacer();
    const n = isSmall ? 14 : 30, d = isSmall ? 7 : 8;
    const im = w.addImage(dotBar(pct, n, d, T.fg, T.line));
    im.imageSize = new Size(n * d, d);
  }
  w.addSpacer();
}
await show(w);
"""#

    public static let githubHeatmapCode = kit + #"""
// GitHub 热力 · 参数 用户名 · 离线伪数据
const st = load("scrita_github.json", { user: "liueggy" });
const p = (args.widgetParameter || "").trim();
if (st.param !== p) { if (p) st.user = p; st.param = p; }
if (qp.user) st.user = qp.user;
if (!config.runsInWidget && !qp.user) {
  const a = new Alert();
  a.title = "GitHub 热力"; a.message = "用户名";
  a.addTextField("username", st.user);
  a.addAction("保存"); a.addCancelAction("仅预览");
  if ((await a.presentAlert()) === 0 && a.textFieldValue(0)) st.user = a.textFieldValue(0);
}
save("scrita_github.json", st);
const weeks = fam === "large" ? 26 : (isSmall ? 12 : 22);
let levels = [], live = false;
try {
  const r = new Request("https://github-contributions-api.jogruber.de/v4/" + encodeURIComponent(st.user) + "?y=last");
  r.timeoutInterval = 6;
  const j = await r.loadJSON();
  if (j && Array.isArray(j.contributions)) { levels = j.contributions.map(c => c.level || 0); live = true; }
} catch (e) {}
if (!levels.length) {
  let s = 7;
  for (let i = 0; i < 400; i++) { s = (s * 9301 + 49297) % 233280; levels.push(Math.floor((s / 233280) * 5)); }
}
levels = levels.slice(-weeks * 7);
const shades = [T.line, new Color("#D71921", 0.28), new Color("#D71921", 0.5), new Color("#D71921", 0.75), new Color("#D71921")];
const w = newWidget();
if (isLock) {
  const activeDays = levels.slice(-7).filter(x => x > 0).length;
  lockSummary(w, "近七日贡献", activeDays + "/7", live ? "活跃天数" : "离线示例", "活跃", run, activeDays / 7 * 100);
} else {
  header(w, "GITHUB / " + st.user.toUpperCase(), live ? "LIVE" : "OFFLINE", "https://github.com/" + st.user);
  w.addSpacer();
  const d = isSmall ? 8 : (fam === "large" ? 11 : 12);
  const c = canvas(weeks * d, 7 * d);
  levels.forEach((lv, i) => {
    c.setFillColor(shades[Math.min(4, lv)]);
    c.fillEllipse(new Rect(Math.floor(i / 7) * d + d * 0.1, (i % 7) * d + d * 0.1, d * 0.8, d * 0.8));
  });
  const im = w.addImage(c.getImage());
  im.imageSize = new Size(weeks * d, 7 * d);
  if (im.leftAlignImage) im.leftAlignImage();
  w.addSpacer();
}
await show(w);
"""#

    public static let batteryDashboardCode = kit + #"""
// 电量 · 点阵电量条 · 低电量提醒阈值
const st = load("scrita_battery.json", { low: 20 });
if (qp.low) st.low = Math.max(5, Math.min(50, parseInt(qp.low) || 20));
if (!config.runsInWidget && !qp.low) {
  const i = await menu("低电量阈值", "当前 " + st.low + "%", ["10%", "20%", "30%"]);
  if (i >= 0 && i < 3) st.low = [10, 20, 30][i];
}
save("scrita_battery.json", st);
const lvl = Device.batteryLevel();
const pct = Math.round(lvl * 100);
const charging = Device.isCharging();
const low = pct <= st.low;
const w = newWidget();
if (isLock) {
  lockSummary(w, charging ? "充电中" : "电池电量", pct + "%", "低电量阈值 " + st.low + "%", "电量", run + "?low=" + (st.low >= 30 ? 10 : st.low + 10), pct);
} else {
  header(w, "BATTERY", charging ? "CHARGING" : (low ? "LOW" : "OK"), run + "?low=" + (st.low >= 30 ? 10 : st.low + 10));
  w.addSpacer();
  big(w, pct + "%", isSmall ? 5 : 8, low ? T.red : T.fg);
  w.addSpacer();
  const n = isSmall ? 14 : 28, d = isSmall ? 7 : 9;
  const im = w.addImage(dotBar(lvl, n, d, low ? T.red : T.fg, T.line));
  im.imageSize = new Size(n * d, d);
  label(w, "THRESHOLD " + st.low + "%", 9, T.dim);
}
await show(w);
"""#

    public static let accountCode = kit + #"""
// GitHub · 仅将令牌发送至 GitHub 官方 API。不要在代码或组件参数中填写密钥。
const key = "scrita.github." + Script.name();
const st = load("account.json", { visible: true });
const act = args.widgetAction || {};
const id = act.id || qp.action;
let status = "GUEST";
if (id === "visibility") {
  st.visible = typeof act.isOn === "boolean" ? act.isOn : !st.visible;
}
if (id === "logout") {
  Keychain.remove(key);
  delete st.user;
}
let token = Keychain.contains(key) ? Keychain.get(key) : "";
const wantsLogin = id === "login" || (!id && !token && config.runsInApp);
if (wantsLogin && config.scritaNetworkEnabled === false) {
  status = "OFFLINE";
  await menu("需要实时网络", "请开启实时网络后再登录。离线时可以体验资料开关。", ["知道了"]);
} else if (wantsLogin) {
  const form = new Alert();
  form.title = "连接 GitHub";
  form.message = "先开启实时网络。仅向 api.github.com/user 发送令牌，使用最小只读权限。不要输入账号密码。";
  form.addSecureTextField("GitHub Token");
  form.addAction("验证并登录");
  form.addCancelAction("取消");
  if (await form.presentAlert() === 0) {
    token = form.textFieldValue(0).trim();
    if (!token) status = "EMPTY TOKEN";
  }
}
if (token && id !== "visibility") {
  const r = new Request("https://api.github.com/user");
  r.headers = { Authorization: "Bearer " + token, Accept: "application/vnd.github+json" };
  r.timeoutInterval = 8;
  try {
    const raw = await r.loadString();
    const code = r.response.statusCode;
    const user = code === 200 ? JSON.parse(raw) : null;
    if (code === 200 && user && typeof user.login === "string" && user.login) {
      Keychain.set(key, token);
      st.user = { login: user.login, repos: Number(user.public_repos) || 0, followers: Number(user.followers) || 0 };
      status = "LIVE";
    } else if (code === 401) {
      Keychain.remove(key);
      delete st.user;
      status = "HTTP 401";
    } else status = "HTTP " + code;
  } catch (_) {
    status = st.user ? "CACHED" : "OFFLINE";
  }
} else if (st.user) status = "CACHED";
save("account.json", st);
const w = newWidget();
if (isLock) {
  lockSummary(w, "GitHub", st.user ? "已连接" : "未连接", "锁屏隐藏账户详情", "账户", run);
} else {
  header(w, "GITHUB", status, null);
  w.addSpacer();
  const name = st.user ? (st.visible ? "@" + st.user.login : "••••••") : "未登录";
  const title = label(w, name, isSmall ? 14 : 20, T.fg);
  if (st.user && st.visible) title.url = "https://github.com/" + encodeURIComponent(st.user.login);
  if (st.user && st.visible) label(w, st.user.repos + " REPOS  /  " + st.user.followers + " FOLLOWERS", 10, T.dim);
  else label(w, st.user ? "资料已隐藏" : "开启联网后验证令牌", 10, T.dim);
  w.addSpacer();
  const controls = w.addStack();
  controls.spacing = 6;
  const action = st.user ? "logout" : "login";
  const caption = st.user ? "退出" : "登录";
  if (typeof controls.addButton === "function" && typeof controls.addToggle === "function") {
    controls.addButton(caption, { id: action });
    controls.addToggle("资料", st.visible, { id: "visibility" });
    if (!isSmall && typeof controls.addRefreshButton === "function") controls.addRefreshButton("刷新");
  } else {
    label(controls, caption, 12, T.red).url = run + "?action=" + action;
    label(controls, "资料", 12, T.fg).url = run + "?action=visibility";
  }
}
await show(w);
"""#

    public static var allTemplates: [WidgetProject] {
        func make(
            _ name: String, _ category: String, _ code: String, _ param: String,
            _ preferred: WidgetFamily, _ families: [WidgetFamily], _ note: String
        ) -> WidgetProject {
            WidgetProject(
                name: name,
                category: category,
                code: code,
                widgetParameter: param,
                preferredFamily: preferred,
                supportedFamilies: families.filter { !$0.isLockScreen } + WidgetFamily.lockScreenChoices,
                versions: [WidgetSnapshot(version: 1, source: .template, note: note, code: code)]
            )
        }
        return [
            make("服务器监控", "图表", serverMonitorCode, "node=tokyo", .medium, [.small, .medium, .large, .accessoryRectangular], "点阵延迟与资源条"),
            make("倒数日", "桌面", countdownCode, "2027-01-01", .medium, [.small, .medium, .accessoryRectangular], "点阵天数与可改日期"),
            make("专注计数", "锁屏", focusRingCode, "", .medium, [.small, .medium, .accessoryCircular], "点阵环与 +1 打卡"),
            make("汇率", "数据", fxWeatherCode, "CNY/JPY", .medium, [.small, .medium], "实时汇率与离线回退"),
            make("GitHub 账户", "工具", accountCode, "", .medium, [.small, .medium, .large], "令牌登录、资料开关和刷新"),
            make("习惯打卡", "桌面", habitTrackerCode, "", .medium, [.small, .medium], "七日点阵与点击打卡"),
            make("年度进度", "数据", auroraCalendarCode, "", .medium, [.small, .medium, .large], "年 / 月点阵进度"),
            make("GitHub 热力", "图表", githubHeatmapCode, "liueggy", .medium, [.small, .medium, .large], "贡献点阵热力图"),
            make("电量", "工具", batteryDashboardCode, "", .medium, [.small, .medium, .accessoryCircular], "点阵电量条与阈值")
        ]
    }

    public static var starterProjects: [WidgetProject] {
        Array(allTemplates.prefix(4))
    }

    public static func upgradedCode(forLegacyProjectNamed name: String) -> String? {
        switch name {
        case "服务器监控环", "服务器监控": return serverMonitorCode
        case "考研倒数日", "流光倒数日", "倒数日": return countdownCode
        case "专注进度环", "专注计数": return focusRingCode
        case "汇率与天气", "汇率": return fxWeatherCode
        default: return nil
        }
    }
}
