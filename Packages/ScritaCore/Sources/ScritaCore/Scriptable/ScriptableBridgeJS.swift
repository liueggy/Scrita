import Foundation

/// JavaScript runtime shim implementing core Scriptable widget APIs inside JavaScriptCore.
/// Serializes ListWidget trees and DrawContext canvases into ScritaCore's Codable Widget IR.
public enum ScriptableBridgeJS {
    public static let source: String = #"""
(function(global) {
  const __canvases = {};
  let __canvasSeq = 0;
  let __widgetOutput = null;
  let __completed = false;
  const __kv = Object.assign(Object.create(null), global.__scritaInitialKV || {});
  const __files = Object.assign(Object.create(null), global.__scritaInitialFiles || {});

  function __normColor(c) {
    if (!c) return { lightHex: "#FFFFFF", darkHex: "#FFFFFF", alpha: 1 };
    if (c instanceof Color) return { lightHex: c.lightHex, darkHex: c.darkHex, alpha: c.alpha };
    if (typeof c === "string") return { lightHex: c, darkHex: c, alpha: 1 };
    return { lightHex: c.hex || "#FFFFFF", darkHex: c.darkHex || c.hex || "#FFFFFF", alpha: c.alpha ?? 1 };
  }

  function __normFont(f) {
    if (!f) return { size: 14, weight: "regular", design: "default", isItalic: false };
    if (f instanceof Font) return { size: f.size, weight: f.weight, design: f.design, isItalic: f.isItalic };
    return { size: 14, weight: "regular", design: "default", isItalic: false };
  }

  class Color {
    constructor(hex, alpha = 1) {
      this.hex = String(hex || "#FFFFFF");
      this.lightHex = this.hex;
      this.darkHex = this.hex;
      this.alpha = typeof alpha === "number" ? alpha : 1;
    }
    static dynamic(light, dark) {
      const l = __normColor(light);
      const d = __normColor(dark);
      const c = new Color(l.lightHex, l.alpha);
      c.lightHex = l.lightHex;
      c.darkHex = d.darkHex;
      return c;
    }
    static black() { return new Color("#000000"); }
    static darkGray() { return new Color("#555555"); }
    static lightGray() { return new Color("#AAAAAA"); }
    static white() { return new Color("#FFFFFF"); }
    static gray() { return new Color("#8E8E93"); }
    static red() { return new Color("#FF3B30"); }
    static green() { return new Color("#34C759"); }
    static blue() { return new Color("#007AFF"); }
    static cyan() { return new Color("#32ADE6"); }
    static yellow() { return new Color("#FFCC00"); }
    static magenta() { return new Color("#FF2D55"); }
    static pink() { return new Color("#FF2D55"); }
    static orange() { return new Color("#FF9500"); }
    static purple() { return new Color("#AF52DE"); }
    static indigo() { return new Color("#5856D6"); }
    static teal() { return new Color("#30B0C7"); }
    static mint() { return new Color("#00C7BE"); }
    static brown() { return new Color("#A2845E"); }
    static clear() { return new Color("#000000", 0); }
  }

  class Size {
    constructor(width, height) { this.width = Number(width) || 0; this.height = Number(height) || 0; }
  }
  class Point {
    constructor(x, y) { this.x = Number(x) || 0; this.y = Number(y) || 0; }
  }
  class Rect {
    constructor(x, y, width, height) {
      this.x = Number(x) || 0; this.y = Number(y) || 0;
      this.width = Number(width) || 0; this.height = Number(height) || 0;
    }
  }

  class Font {
    constructor(name, size) {
      this.name = name || "system";
      this.size = Number(size) || 14;
      this.weight = "regular";
      this.design = "default";
      this.isItalic = false;
    }
    static _make(size, weight, design = "default", italic = false) {
      const f = new Font("system", size);
      f.weight = weight; f.design = design; f.isItalic = italic;
      return f;
    }
    static systemFont(s) { return Font._make(s, "regular"); }
    static ultraLightSystemFont(s) { return Font._make(s, "ultraLight"); }
    static thinSystemFont(s) { return Font._make(s, "thin"); }
    static lightSystemFont(s) { return Font._make(s, "light"); }
    static regularSystemFont(s) { return Font._make(s, "regular"); }
    static mediumSystemFont(s) { return Font._make(s, "medium"); }
    static semiboldSystemFont(s) { return Font._make(s, "semibold"); }
    static boldSystemFont(s) { return Font._make(s, "bold"); }
    static heavySystemFont(s) { return Font._make(s, "heavy"); }
    static blackSystemFont(s) { return Font._make(s, "black"); }
    static italicSystemFont(s) { return Font._make(s, "regular", "default", true); }
    static thinMonospacedSystemFont(s) { return Font._make(s, "thin", "monospaced"); }
    static lightMonospacedSystemFont(s) { return Font._make(s, "light", "monospaced"); }
    static boldMonospacedSystemFont(s) { return Font._make(s, "bold", "monospaced"); }
    static heavyMonospacedSystemFont(s) { return Font._make(s, "heavy", "monospaced"); }
    static blackMonospacedSystemFont(s) { return Font._make(s, "black", "monospaced"); }
    static regularMonospacedSystemFont(s) { return Font._make(s, "regular", "monospaced"); }
    static mediumMonospacedSystemFont(s) { return Font._make(s, "medium", "monospaced"); }
    static semiboldMonospacedSystemFont(s) { return Font._make(s, "semibold", "monospaced"); }
    static regularRoundedSystemFont(s) { return Font._make(s, "regular", "rounded"); }
    static mediumRoundedSystemFont(s) { return Font._make(s, "medium", "rounded"); }
    static semiboldRoundedSystemFont(s) { return Font._make(s, "semibold", "rounded"); }
    static boldRoundedSystemFont(s) { return Font._make(s, "bold", "rounded"); }
    static heavyRoundedSystemFont(s) { return Font._make(s, "heavy", "rounded"); }
    static largeTitle() { return Font._make(34, "regular"); }
    static title() { return Font._make(28, "regular"); }
    static title1() { return Font._make(28, "regular"); }
    static title2() { return Font._make(22, "regular"); }
    static title3() { return Font._make(20, "regular"); }
    static headline() { return Font._make(17, "semibold"); }
    static body() { return Font._make(17, "regular"); }
    static subheadline() { return Font._make(15, "regular"); }
    static footnote() { return Font._make(13, "regular"); }
    static caption() { return Font._make(12, "regular"); }
    static caption1() { return Font._make(12, "regular"); }
    static caption2() { return Font._make(11, "regular"); }
  }

  class LinearGradient {
    constructor() {
      this.colors = [];
      this.locations = [];
      this.startPoint = new Point(0, 0);
      this.endPoint = new Point(0, 1);
    }
  }

  class ImageRef {
    constructor(props) { Object.assign(this, props); }
  }

  class SFSymbol {
    constructor(name) {
      this.name = name || "square";
      this._size = 24;
      this.image = new ImageRef({ sfSymbolName: this.name, sfSymbolSize: this._size });
    }
    static named(name) { return new SFSymbol(name); }
    applyFont(font) {
      if (font && font.size) {
        this._size = font.size;
        this.image.sfSymbolSize = font.size;
      }
    }
    applyUltraLightWeight() {} applyThinWeight() {} applyLightWeight() {}
    applyRegularWeight() {} applyMediumWeight() {} applySemiboldWeight() {}
    applyBoldWeight() {} applyHeavyWeight() {} applyBlackWeight() {}
    applyHierarchicalColor() {} applyMonochromeColor() {} applyPaletteColor() {}
  }

  class Path {
    constructor() { this._ops = []; }
    move(pt) { this._ops.push({ op: "move", x: pt.x, y: pt.y }); }
    addLine(pt) { this._ops.push({ op: "line", x: pt.x, y: pt.y }); }
    addLines(pts) {
      if (!Array.isArray(pts) || pts.length === 0) return;
      this.move(pts[0]);
      for (let i = 1; i < pts.length; i++) this.addLine(pts[i]);
    }
    addRect(r) {
      this.move({ x: r.x, y: r.y });
      this.addLine({ x: r.x + r.width, y: r.y });
      this.addLine({ x: r.x + r.width, y: r.y + r.height });
      this.addLine({ x: r.x, y: r.y + r.height });
      this.closeSubpath();
    }
    addEllipse(r) {
      const cx = r.x + r.width / 2, cy = r.y + r.height / 2;
      const rx = r.width / 2, ry = r.height / 2;
      const steps = 48;
      for (let i = 0; i <= steps; i++) {
        const a = (i / steps) * Math.PI * 2;
        const p = { x: cx + Math.cos(a) * rx, y: cy + Math.sin(a) * ry };
        if (i === 0) this.move(p); else this.addLine(p);
      }
      this.closeSubpath();
    }
    addRoundedRect(r, cw, ch) {
      const rx = Math.max(0, Math.min(Number(cw) || 0, r.width / 2));
      const ry = Math.max(0, Math.min(Number(ch ?? cw) || 0, r.height / 2));
      const steps = 8;
      const corners = [
        { cx: r.x + r.width - rx, cy: r.y + ry, start: -Math.PI / 2, end: 0 },
        { cx: r.x + r.width - rx, cy: r.y + r.height - ry, start: 0, end: Math.PI / 2 },
        { cx: r.x + rx, cy: r.y + r.height - ry, start: Math.PI / 2, end: Math.PI },
        { cx: r.x + rx, cy: r.y + ry, start: Math.PI, end: Math.PI * 1.5 }
      ];
      let first = true;
      for (const c of corners) {
        for (let i = 0; i <= steps; i++) {
          const a = c.start + (c.end - c.start) * (i / steps);
          const p = { x: c.cx + Math.cos(a) * rx, y: c.cy + Math.sin(a) * ry };
          if (first) { this.move(p); first = false; } else { this.addLine(p); }
        }
      }
      this.closeSubpath();
    }
    addQuadCurve(pt, cp) {
      const last = this._ops.length ? this._ops[this._ops.length - 1] : { x: 0, y: 0 };
      const sx = last.x || 0, sy = last.y || 0;
      const steps = 16;
      for (let i = 1; i <= steps; i++) {
        const t = i / steps, mt = 1 - t;
        this.addLine({
          x: mt * mt * sx + 2 * mt * t * cp.x + t * t * pt.x,
          y: mt * mt * sy + 2 * mt * t * cp.y + t * t * pt.y
        });
      }
    }
    addCurve(pt, cp1, cp2) {
      const last = this._ops.length ? this._ops[this._ops.length - 1] : { x: 0, y: 0 };
      const sx = last.x || 0, sy = last.y || 0;
      const steps = 20;
      for (let i = 1; i <= steps; i++) {
        const t = i / steps, mt = 1 - t;
        this.addLine({
          x: mt * mt * mt * sx + 3 * mt * mt * t * cp1.x + 3 * mt * t * t * cp2.x + t * t * t * pt.x,
          y: mt * mt * mt * sy + 3 * mt * mt * t * cp1.y + 3 * mt * t * t * cp2.y + t * t * t * pt.y
        });
      }
    }
    addArc(center, radius, startAngle, endAngle, ccw = false) {
      const cx = center.x || 0, cy = center.y || 0, r = Number(radius) || 0;
      let start = Number(startAngle) || 0, end = Number(endAngle) || 0;
      if (ccw && end > start) end -= Math.PI * 2;
      if (!ccw && end < start) end += Math.PI * 2;
      const steps = 40;
      for (let i = 0; i <= steps; i++) {
        const a = start + (end - start) * (i / steps);
        const p = { x: cx + Math.cos(a) * r, y: cy + Math.sin(a) * r };
        if (i === 0 && this._ops.length === 0) this.move(p); else this.addLine(p);
      }
    }
    closeSubpath() { this._ops.push({ op: "close", x: 0, y: 0 }); }
  }

  class DrawContext {
    constructor() {
      this.size = new Size(100, 100);
      this.opaque = false;
      this.respectScreenScale = false;
      this._commands = [];
      this._path = new Path();
      this._font = Font.systemFont(14);
      this._fillColor = Color.white();
      this._textColor = Color.white();
      this._strokeColor = Color.white();
      this._lineWidth = 1;
      this._align = "left";
    }
    setFillColor(c) {
      this._fillColor = c;
      this._commands.push({ op: "setFillColor", color: __normColor(c) });
    }
    setStrokeColor(c) {
      this._strokeColor = c;
      this._commands.push({ op: "setStrokeColor", color: __normColor(c) });
    }
    setLineWidth(w) {
      this._lineWidth = Number(w) || 1;
      this._commands.push({ op: "setLineWidth", lineWidth: this._lineWidth });
    }
    setLineCap() {}
    setLineJoin() {}
    setLineDash() {}
    setOpacity() {}
    setFont(f) { this._font = f; }
    setTextColor(c) { this._textColor = c; }
    setTextAlignedLeft() { this._align = "left"; }
    setTextAlignedCenter() { this._align = "center"; }
    setTextAlignedRight() { this._align = "right"; }
    fill(rect) { this.fillRect(rect); }
    fillRect(r) {
      this._commands.push({ op: "fillRect", color: __normColor(this._fillColor), rect: { x: r.x, y: r.y, width: r.width, height: r.height } });
    }
    stroke(rect) { this.strokeRect(rect); }
    strokeRect(r) {
      this._commands.push({ op: "strokeRect", color: __normColor(this._strokeColor), lineWidth: this._lineWidth, rect: { x: r.x, y: r.y, width: r.width, height: r.height } });
    }
    fillEllipse(r) {
      this._commands.push({ op: "fillEllipse", color: __normColor(this._fillColor), rect: { x: r.x, y: r.y, width: r.width, height: r.height } });
    }
    strokeEllipse(r) {
      this._commands.push({ op: "strokeEllipse", color: __normColor(this._strokeColor), lineWidth: this._lineWidth, rect: { x: r.x, y: r.y, width: r.width, height: r.height } });
    }
    addPath(p) {
      if (p && Array.isArray(p._ops)) this._path._ops = this._path._ops.concat(p._ops);
    }
    strokePath() {
      this._commands.push({ op: "strokePath", color: __normColor(this._strokeColor), lineWidth: this._lineWidth, lineCap: "round", points: this._path._ops.slice() });
      this._path = new Path();
    }
    fillPath() {
      this._commands.push({ op: "fillPath", color: __normColor(this._fillColor), points: this._path._ops.slice() });
      this._path = new Path();
    }
    drawText(text, pt) {
      this._commands.push({ op: "drawText", text: String(text), color: __normColor(this._textColor), font: __normFont(this._font), point: { x: pt.x, y: pt.y }, alignment: this._align });
    }
    drawTextInRect(text, r) {
      this._commands.push({ op: "drawTextInRect", text: String(text), color: __normColor(this._textColor), font: __normFont(this._font), rect: { x: r.x, y: r.y, width: r.width, height: r.height }, alignment: this._align });
    }
    drawImageInRect(img, r) {
      if (!img) return;
      this._commands.push({
        op: "drawImage",
        rect: { x: r.x, y: r.y, width: r.width, height: r.height },
        color: __normColor(this._fillColor),
        sfSymbolName: img.sfSymbolName || null,
        canvasId: img.canvasId || null,
        remoteDataBase64: img.remoteDataBase64 || null
      });
    }
    drawImageAtPoint(img, pt) {
      if (!img) return;
      const sz = img.sfSymbolSize || 24;
      this.drawImageInRect(img, new Rect(pt.x, pt.y, sz, sz));
    }
    getImage() {
      const id = "canvas_" + (++__canvasSeq);
      __canvases[id] = {
        id,
        width: this.size.width || 100,
        height: this.size.height || 100,
        opaque: !!this.opaque,
        commands: this._commands.slice()
      };
      return new ImageRef({ canvasId: id });
    }
  }

  class WidgetText {
    constructor(text) {
      this.text = String(text ?? "");
      this.font = Font.systemFont(14);
      this.textColor = null;
      this.textOpacity = 1;
      this.lineLimit = null;
      this.minimumScaleFactor = 1;
      this.shadowColor = null;
      this.shadowRadius = 0;
      this.shadowOffset = new Point(0, 0);
      this._alignment = "leading";
    }
    leftAlignText() { this._alignment = "leading"; }
    centerAlignText() { this._alignment = "center"; }
    rightAlignText() { this._alignment = "trailing"; }
    _serialize() {
      return {
        type: "text",
        payload: {
          url: this.url ? String(this.url) : null,
          text: this.text,
          font: __normFont(this.font),
          textColor: this.textColor ? __normColor(this.textColor) : null,
          textOpacity: this.textOpacity,
          lineLimit: this.lineLimit,
          minimumScaleFactor: this.minimumScaleFactor,
          alignment: this._alignment,
          shadowColor: this.shadowColor ? __normColor(this.shadowColor) : null,
          shadowRadius: this.shadowRadius,
          shadowOffset: { x: this.shadowOffset.x, y: this.shadowOffset.y }
        }
      };
    }
  }

  class WidgetDate {
    constructor(date) {
      this.date = date instanceof Date ? date : new Date();
      this.font = Font.systemFont(14);
      this.textColor = null;
      this.textOpacity = 1;
      this._style = "date";
      this._alignment = "leading";
    }
    applyTimeStyle() { this._style = "time"; }
    applyDateStyle() { this._style = "date"; }
    applyRelativeStyle() { this._style = "relative"; }
    applyOffsetStyle() { this._style = "offset"; }
    applyTimerStyle() { this._style = "timer"; }
    leftAlignText() { this._alignment = "leading"; }
    centerAlignText() { this._alignment = "center"; }
    rightAlignText() { this._alignment = "trailing"; }
    _serialize() {
      return {
        type: "date",
        payload: {
          url: this.url ? String(this.url) : null,
          timestampMs: this.date.getTime(),
          style: this._style,
          font: __normFont(this.font),
          textColor: this.textColor ? __normColor(this.textColor) : null,
          textOpacity: this.textOpacity,
          alignment: this._alignment
        }
      };
    }
  }

  class WidgetImage {
    constructor(img) {
      this.image = img;
      this.imageSize = null;
      this.cornerRadius = 0;
      this.tintColor = null;
      this.imageOpacity = 1;
      this.resizable = true;
      this._contentMode = "fit";
      this._alignment = "leading";
    }
    applyFittingContentMode() { this._contentMode = "fit"; }
    applyFillingContentMode() { this._contentMode = "fill"; }
    leftAlignImage() { this._alignment = "leading"; }
    centerAlignImage() { this._alignment = "center"; }
    rightAlignImage() { this._alignment = "trailing"; }
    _serialize() {
      const ref = this.image || {};
      return {
        type: "image",
        payload: {
          url: this.url ? String(this.url) : null,
          canvasId: ref.canvasId || null,
          sfSymbolName: ref.sfSymbolName || null,
          sfSymbolSize: ref.sfSymbolSize || null,
          remoteDataBase64: ref.remoteDataBase64 || null,
          imageSize: this.imageSize ? { width: this.imageSize.width, height: this.imageSize.height } : null,
          cornerRadius: this.cornerRadius,
          contentMode: this._contentMode,
          tintColor: this.tintColor ? __normColor(this.tintColor) : null,
          opacity: this.imageOpacity,
          alignment: this._alignment,
          resizable: !!this.resizable
        }
      };
    }
  }

  class WidgetSpacer {
    constructor(length) { this.length = typeof length === "number" ? length : null; }
    _serialize() { return { type: "spacer", payload: { length: this.length } }; }
  }

  class WidgetControl {
    constructor(kind, title, actionId = null, isOn = null) {
      this.kind = kind;
      this.title = String(title ?? "");
      this.actionId = actionId ? String(actionId) : null;
      this.isOn = typeof isOn === "boolean" ? isOn : null;
    }
    _serialize() {
      return {
        type: "control",
        payload: {
          kind: this.kind,
          title: this.title,
          actionId: this.actionId,
          isOn: this.isOn
        }
      };
    }
  }

  class WidgetProgress {
    constructor(value, options) {
      const opts = options || {};
      this.value = Math.max(0, Math.min(100, Number(value) || 0));
      this.style = opts.style === "linear" ? "linear" : "circular";
      this.progressColor = opts.progressColor || null;
      this.trackColor = opts.trackColor || null;
      this.thickness = typeof opts.thickness === "number" ? opts.thickness : null;
      this.size = this.style === "linear" ? new Size(120, this.thickness || 6) : new Size(40, 40);
      this._layout = "vertical";
      this._alignment = "center";
      this.spacing = 0;
      this._children = [];
    }
    layoutHorizontally() { this._layout = "horizontal"; }
    layoutVertically() { this._layout = "vertical"; }
    topAlignContent() { this._alignment = "top"; }
    centerAlignContent() { this._alignment = "center"; }
    bottomAlignContent() { this._alignment = "bottom"; }
    addText(t) { const n = new WidgetText(t); this._children.push(n); return n; }
    addDate(d) { const n = new WidgetDate(d); this._children.push(n); return n; }
    addImage(i) { const n = new WidgetImage(i); this._children.push(n); return n; }
    addSpacer(len) { const n = new WidgetSpacer(len); this._children.push(n); return n; }
    addStack() { const n = new WidgetStack(); this._children.push(n); return n; }
    _serialize() {
      return {
        type: "progress",
        payload: {
          value: this.value,
          style: this.style,
          progressColor: this.progressColor ? __normColor(this.progressColor) : null,
          trackColor: this.trackColor ? __normColor(this.trackColor) : null,
          thickness: this.thickness,
          size: this.size ? { width: this.size.width, height: this.size.height } : null,
          children: this._children.map(c => c._serialize())
        }
      };
    }
  }

  class WidgetStack {
    constructor() {
      this._layout = "horizontal";
      this._alignment = "center";
      this.spacing = 0;
      this._padding = null;
      this.size = null;
      this.cornerRadius = 0;
      this.backgroundColor = null;
      this.backgroundGradient = null;
      this.backgroundImage = null;
      this.borderColor = null;
      this.borderWidth = 0;
      this.url = null;
      this._actionId = null;
      this._actionTitle = null;
      this._children = [];
    }
    layoutHorizontally() { this._layout = "horizontal"; }
    layoutVertically() { this._layout = "vertical"; }
    topAlignContent() { this._alignment = "top"; }
    centerAlignContent() { this._alignment = "center"; }
    bottomAlignContent() { this._alignment = "bottom"; }
    setPadding(t, l, b, r) { this._padding = { top: t, leading: l, bottom: b, trailing: r }; }
    useDefaultPadding() { this._padding = { top: 8, leading: 8, bottom: 8, trailing: 8 }; }
    setAction(title, options) {
      if (title === null && !options) { this._actionTitle = null; this._actionId = null; return; }
      this._actionTitle = title ? String(title) : null;
      this._actionId = options && options.id ? String(options.id) : null;
    }
    addText(t) { const n = new WidgetText(t); this._children.push(n); return n; }
    addDate(d) { const n = new WidgetDate(d); this._children.push(n); return n; }
    addImage(i) { const n = new WidgetImage(i); this._children.push(n); return n; }
    addSpacer(len) { const n = new WidgetSpacer(len); this._children.push(n); return n; }
    addStack() { const n = new WidgetStack(); this._children.push(n); return n; }
    addProgress(value, options) { const n = new WidgetProgress(value, options); this._children.push(n); return n; }
    addButton(title, options) { const n = new WidgetControl("button", title, options && options.id, null); this._children.push(n); return n; }
    addRefreshButton(title) { const n = new WidgetControl("refresh", title, null, null); this._children.push(n); return n; }
    addToggle(title, isOn, options) { const n = new WidgetControl("toggle", title, options && options.id, !!isOn); this._children.push(n); return n; }
    _serialize() {
      return {
        type: "stack",
        payload: {
          layout: this._layout,
          alignment: this._alignment,
          spacing: this.spacing,
          padding: this._padding,
          size: this.size ? { width: this.size.width, height: this.size.height } : null,
          cornerRadius: this.cornerRadius,
          backgroundColor: this.backgroundColor ? __normColor(this.backgroundColor) : null,
          backgroundGradient: this.backgroundGradient ? {
            colors: (this.backgroundGradient.colors || []).map(__normColor),
            locations: this.backgroundGradient.locations || [],
            startPoint: { x: this.backgroundGradient.startPoint?.x ?? 0, y: this.backgroundGradient.startPoint?.y ?? 0 },
            endPoint: { x: this.backgroundGradient.endPoint?.x ?? 0, y: this.backgroundGradient.endPoint?.y ?? 1 }
          } : null,
          backgroundImage: this.backgroundImage ? {
            canvasId: this.backgroundImage.canvasId || null,
            sfSymbolName: this.backgroundImage.sfSymbolName || null,
            remoteDataBase64: this.backgroundImage.remoteDataBase64 || null,
            cornerRadius: this.cornerRadius || 0,
            contentMode: "fill",
            opacity: 1,
            alignment: "center",
            resizable: true
          } : null,
          border: this.borderColor && this.borderWidth > 0 ? { color: __normColor(this.borderColor), width: this.borderWidth } : null,
          url: this.url ? String(this.url) : null,
          actionId: this._actionId,
          actionTitle: this._actionTitle,
          children: this._children.map(c => c._serialize())
        }
      };
    }
  }

  class ListWidget {
    constructor() {
      this.backgroundColor = null;
      this.backgroundGradient = null;
      this.backgroundImage = null;
      this.backgroundStyle = "default";
      this.refreshAfterDate = null;
      this.addAccessoryWidgetBackground = false;
      this.spacing = 0;
      this.url = null;
      this._padding = { top: 14, leading: 14, bottom: 14, trailing: 14 };
      this._children = [];
    }
    setPadding(t, l, b, r) { this._padding = { top: t, leading: l, bottom: b, trailing: r }; }
    useDefaultPadding() { this._padding = { top: 14, leading: 14, bottom: 14, trailing: 14 }; }
    addText(t) { const n = new WidgetText(t); this._children.push(n); return n; }
    addDate(d) { const n = new WidgetDate(d); this._children.push(n); return n; }
    addImage(i) { const n = new WidgetImage(i); this._children.push(n); return n; }
    addSpacer(len) { const n = new WidgetSpacer(len); this._children.push(n); return n; }
    addStack() { const n = new WidgetStack(); this._children.push(n); return n; }
    addProgress(value, options) { const n = new WidgetProgress(value, options); this._children.push(n); return n; }
    addButton(title, options) { const n = new WidgetControl("button", title, options && options.id, null); this._children.push(n); return n; }
    addRefreshButton(title) { const n = new WidgetControl("refresh", title, null, null); this._children.push(n); return n; }
    addToggle(title, isOn, options) { const n = new WidgetControl("toggle", title, options && options.id, !!isOn); this._children.push(n); return n; }
    presentSmall() { __widgetOutput = this; return Promise.resolve(); }
    presentMedium() { __widgetOutput = this; return Promise.resolve(); }
    presentLarge() { __widgetOutput = this; return Promise.resolve(); }
    presentAccessoryCircular() { __widgetOutput = this; return Promise.resolve(); }
    presentAccessoryRectangular() { __widgetOutput = this; return Promise.resolve(); }
    presentAccessoryInline() { __widgetOutput = this; return Promise.resolve(); }
    _serialize() {
      return {
        backgroundColor: this.backgroundColor ? __normColor(this.backgroundColor) : null,
        backgroundGradient: this.backgroundGradient ? {
          colors: (this.backgroundGradient.colors || []).map(__normColor),
          locations: this.backgroundGradient.locations || [],
          startPoint: { x: this.backgroundGradient.startPoint?.x ?? 0, y: this.backgroundGradient.startPoint?.y ?? 0 },
          endPoint: { x: this.backgroundGradient.endPoint?.x ?? 0, y: this.backgroundGradient.endPoint?.y ?? 1 }
        } : null,
        backgroundImage: this.backgroundImage ? {
          canvasId: this.backgroundImage.canvasId || null,
          sfSymbolName: this.backgroundImage.sfSymbolName || null,
          remoteDataBase64: this.backgroundImage.remoteDataBase64 || null,
          cornerRadius: 0,
          contentMode: "fill",
          opacity: 1,
          alignment: "center",
          resizable: true
        } : null,
        padding: this._padding,
        spacing: this.spacing,
        url: this.url ? String(this.url) : null,
        refreshAfterTimestampMs: this.refreshAfterDate instanceof Date ? this.refreshAfterDate.getTime() : null,
        addAccessoryWidgetBackground: !!this.addAccessoryWidgetBackground,
        children: this._children.map(c => c._serialize())
      };
    }
  }

  class Request {
    constructor(url) {
      this.url = url;
      this.method = "GET";
      this.headers = {};
      this.body = null;
      this.timeoutInterval = 10;
      this.allowInsecureRequest = false;
      this.response = null;
    }
    addParameterToMultipart() {}
    async _perform(image = false) {
      const raw = await global.__scritaFetch(JSON.stringify({
        url: String(this.url),
        method: String(this.method || "GET").toUpperCase(),
        headers: Object.fromEntries(Object.entries(this.headers || {}).map(([k,v]) => [k,String(v)])),
        body: this.body == null ? null : String(this.body),
        timeout: Number(this.timeoutInterval || 10), image
      }));
      const res = JSON.parse(raw);
      this.response = { statusCode: res.statusCode || 0, url: res.url || this.url, headers: res.headers || {} };
      if (res.error) throw new Error(res.error);
      return res.body || "";
    }
    async loadString() { return this._perform(); }
    async loadJSON() {
      const s = await this._perform();
      try { return JSON.parse(s); }
      catch (_) { throw new Error("HTTP " + this.response.statusCode + " · 响应不是有效 JSON"); }
    }
    async loadImage() {
      const raw = await this._perform(true);
      if (!raw || this.response.statusCode >= 400) throw new Error("HTTP " + this.response.statusCode + " · 图片加载失败");
      return new ImageRef({ remoteDataBase64: raw });
    }
  }

  const Keychain = {
    contains: (k) => Object.prototype.hasOwnProperty.call(__kv, k),
    get: (k) => __kv[k] ?? "",
    set: (k, v) => { __kv[k] = String(v); },
    remove: (k) => { delete __kv[k]; }
  };

  const FileManager = {
    local: () => ({
      documentsDirectory: () => "/sandbox/docs",
      allDocumentsDirectory: () => "/sandbox/docs",
      libraryDirectory: () => "/sandbox/lib",
      cacheDirectory: () => "/sandbox/cache",
      temporaryDirectory: () => "/sandbox/tmp",
      bookmarkedPath: (n) => "/sandbox/bookmarks/" + String(n || "default"),
      joinPath: (a, b) => String(a).replace(/\/$/, "") + "/" + String(b).replace(/^\//, ""),
      fileExists: (p) => Object.prototype.hasOwnProperty.call(__files, p),
      isDirectory: () => false,
      fileSize: (p) => (__files[p] ? String(__files[p]).length : 0),
      readString: (p) => __files[p] ?? "",
      writeString: (p, s) => { __files[p] = String(s); },
      read: (p) => new ScriptableData(__files[p] ?? ""),
      write: (p, d) => { __files[p] = d && typeof d.toRawString === "function" ? d.toRawString() : String(d ?? ""); },
      copy: (src, dst) => { if (Object.prototype.hasOwnProperty.call(__files, src)) __files[dst] = __files[src]; },
      move: (src, dst) => { if (Object.prototype.hasOwnProperty.call(__files, src)) { __files[dst] = __files[src]; delete __files[src]; } },
      remove: (p) => { delete __files[p]; },
      listContents: (dir) => {
        const prefix = String(dir || "").replace(/\/$/, "") + "/";
        return Object.keys(__files)
          .filter(k => k.startsWith(prefix))
          .map(k => k.slice(prefix.length).split("/")[0])
          .filter((v, i, a) => v && a.indexOf(v) === i);
      },
      fileModificationDate: (p) => Object.prototype.hasOwnProperty.call(__files, p) ? new Date() : null,
      createDirectory: () => {},
      readImage: () => new ImageRef({ sfSymbolName: "photo", sfSymbolSize: 24 }),
      writeImage: () => {},
      isFileStoredIniCloud: () => false,
      downloadFileFromiCloud: () => Promise.resolve()
    }),
    iCloud: () => FileManager.local()
  };

  function systemRequest(operation, parameters, offline) {
    if (!global.config?.runsInApp || typeof global.__scritaSystem !== "function") return offline();
    const reply = JSON.parse(global.__scritaSystem(JSON.stringify({ ...parameters, operation })));
    if (reply.error) throw new Error(reply.error);
    return reply.data;
  }

  class CalendarEvent {
    static _mockList() {
      const now = Date.now();
      return [
        {
          title: "设计评审",
          startDate: new Date(now + 3600000),
          endDate: new Date(now + 7200000),
          isAllDay: false,
          calendar: { title: "工作", color: new Color("#D71921") }
        },
        {
          title: "晚间跑步",
          startDate: new Date(now + 18000000),
          endDate: new Date(now + 21600000),
          isAllDay: false,
          calendar: { title: "生活", color: new Color("#15803D") }
        }
      ];
    }
    static async _events(operation, parameters = {}) {
      const rows = systemRequest(operation, parameters, () => CalendarEvent._mockList().slice(0, operation === "calendarTomorrow" ? 1 : 2));
      return rows.map(item => ({
        ...item, startDate: new Date(item.startDate), endDate: new Date(item.endDate),
        calendar: { title: item.calendar.title, color: typeof item.calendar.color === "string" ? new Color(item.calendar.color) : item.calendar.color }
      }));
    }
    static today() { return CalendarEvent._events("calendarToday"); }
    static tomorrow() { return CalendarEvent._events("calendarTomorrow"); }
    static between(start, end) { return CalendarEvent._events("calendarBetween", { start: +start, end: +end }); }
  }

  class Reminder {
    static _mockList() {
      const now = Date.now();
      return [
        { title: "提交周报", isCompleted: false, dueDate: new Date(now + 7200000) },
        { title: "整理组件模板", isCompleted: false, dueDate: new Date(now + 14400000) }
      ];
    }
    static async _items(operation) {
      const rows = systemRequest(operation, {}, () => Reminder._mockList().slice(0, operation === "remindersToday" ? 1 : 2));
      return rows.map(item => ({ ...item, dueDate: item.dueDate == null ? null : new Date(item.dueDate) }));
    }
    static allIncomplete() { return Reminder._items("remindersIncomplete"); }
    static allDueToday() { return Reminder._items("remindersToday"); }
  }

  const device = global.__scritaDevice || {};
  const Device = {
    name: () => device.model || "iPhone",
    model: () => device.model || "iPhone",
    systemName: () => device.systemName || "iOS",
    systemVersion: () => device.systemVersion || "26.0",
    isUsingDarkAppearance: () => !!global.__scritaIsDark,
    screenSize: () => new Size(+(device.width || 393), +(device.height || 852)),
    screenScale: () => +(device.scale || 3),
    batteryLevel: () => +(device.battery ?? 0.86),
    isCharging: () => device.charging === "1",
    isFullyCharged: () => device.full === "1",
    isInLowPowerMode: () => device.lowPower === "1",
    locale: () => device.locale || "zh_CN",
    language: () => device.language || "zh-Hans"
  };

  class DateFormatter {
    constructor() { this.dateFormat = "yyyy-MM-dd HH:mm"; }
    string(d) {
      const dt = d instanceof Date ? d : new Date();
      const pad = n => String(n).padStart(2, "0");
      return this.dateFormat
        .replace("yyyy", dt.getFullYear())
        .replace("MM", pad(dt.getMonth() + 1))
        .replace("dd", pad(dt.getDate()))
        .replace("HH", pad(dt.getHours()))
        .replace("mm", pad(dt.getMinutes()))
        .replace("ss", pad(dt.getSeconds()));
    }
  }

  class RelativeDateTimeFormatter {
    useNamedDateTimeStyle() {}
    string(d) {
      const diff = Math.round(((d instanceof Date ? d.getTime() : Date.now()) - Date.now()) / 86400000);
      return diff >= 0 ? `${diff}天后` : `${Math.abs(diff)}天前`;
    }
  }

  let __shortcutOutput = null;
  const Script = {
    setWidget: (w) => { __widgetOutput = w; },
    complete: () => { __completed = true; },
    exit: () => { __completed = true; },
    name: () => global.__scritaScriptName || "Widget",
    openURL: (u) => openPage(u),
    setShortcutOutput: (v) => { __shortcutOutput = v; },
    get shortcutOutput() { return __shortcutOutput; }
  };

  const Widget = {
    preview: (w) => {
      if (w) __widgetOutput = w;
      return Promise.resolve(__widgetOutput);
    },
    reloadAll: () => Promise.resolve(),
    reloadUserWidgets: () => Promise.resolve(),
    reloadTestWidgets: () => Promise.resolve()
  };

  const ScriptableImage = {
    fromData: (d) => new ImageRef({ remoteDataBase64: d && typeof d.toBase64String === "function" ? d.toBase64String() : null, sfSymbolName: "photo", sfSymbolSize: 24 }),
    fromFile: () => new ImageRef({ sfSymbolName: "photo", sfSymbolSize: 24 })
  };

  const __emitLog = (level, items) => {
    const msg = Array.from(items).map(x => {
      if (typeof x === "string") return x;
      try { return JSON.stringify(x); } catch (_) { return String(x); }
    }).join(" ");
    if (global.__scritaLog) global.__scritaLog(level, msg);
  };

  class Alert {
    constructor() {
      this.title = "";
      this.message = "";
      this._actions = [];
      this._textFields = [];
    }
    addAction(t) { this._actions.push({title: String(t), destructive: false}); }
    addDestructiveAction(t) { this._actions.push({title: String(t), destructive: true}); }
    addCancelAction(t) { this._cancel = String(t); }
    addTextField(placeholder, text) {
      this._textFields.push({placeholder: String(placeholder ?? ""), value: String(text ?? ""), secure: false});
    }
    addSecureTextField(placeholder, text) {
      this._textFields.push({placeholder: String(placeholder ?? ""), value: String(text ?? ""), secure: true});
    }
    textFieldValue(idx) { return this._textFields[idx]?.value ?? ""; }
    async present() {
      if (!global.__scritaPresent) return -1;
      const reply = JSON.parse(await global.__scritaPresent(JSON.stringify({
        title: String(this.title ?? ""), message: String(this.message ?? ""),
        actions: this._actions, fields: this._textFields, cancel: this._cancel
      })));
      if (reply.index >= 0) {
        this._textFields.forEach((field, i) => { field.value = reply.values[i] ?? field.value; });
      }
      return reply.index;
    }
    presentAlert() { return this.present(); }
    presentSheet() { return this.present(); }
  }

  class UITableCell {
    static text(t, s) { return { title: String(t ?? ""), subtitle: String(s ?? "") }; }
    static button(t) { return { title: String(t ?? "") }; }
    static image() { return {}; }
  }
  class UITableRow {
    constructor() { this._cells = []; this.isHeader = false; this.height = 44; this.dismissOnSelect = true; this.onSelect = null; }
    addText(t, s) { const c = UITableCell.text(t, s); this._cells.push(c); return c; }
    addButton(t) { const c = UITableCell.button(t); this._cells.push(c); return c; }
    addImage() { const c = UITableCell.image(); this._cells.push(c); return c; }
    addCell(c) { this._cells.push(c); return c; }
  }
  class UITable {
    constructor() { this._rows = []; this.showSeparators = true; }
    addRow(r) { this._rows.push(r); }
    removeAllRows() { this._rows = []; }
    reload() {}
    present() { return Promise.resolve(); }
  }

  const Pasteboard = {
    copy: text => Pasteboard.copyString(text),
    copyString: text => systemRequest("clipboardWrite", { text: String(text) }, () => false),
    paste: () => Pasteboard.pasteString(),
    pasteString: () => systemRequest("clipboardRead", {}, () => "")
  };
  function openPage(url) {
    if (!global.__scritaPresent) return false;
    const reply = JSON.parse(global.__scritaPresent(JSON.stringify({
      title: "", message: "", actions: [], fields: [], url: String(url)
    })));
    return reply.index === 0;
  }
  const Safari = {
    open: openPage,
    openInApp: async (url) => openPage(url)
  };
  class WebView {
    async loadURL(url) { this._url = String(url); }
    async present() { return openPage(this._url); }
    static async loadURL(url) { return openPage(url); }
  }
  class Notification {
    constructor() { this.title = ""; this.body = ""; }
    setTriggerDate(date) {
      if (!Number.isFinite(+date)) throw new Error("通知时间无效");
      this._date = +date;
    }
    async schedule() {
      return systemRequest("notification", { title: String(this.title), text: String(this.body), trigger: this._date }, () => false);
    }
    static allPending() { return Promise.resolve([]); }
    static removeAllPending() { return Promise.resolve(); }
  }
  const Timer = {
    schedule: (interval, repeats, fn) => { return { invalidate: () => {} }; }
  };
  const Location = {
    current: async () => systemRequest("location", {}, () => ({ latitude: 35.68, longitude: 139.77, altitude: 12 })),
    setAccuracyToBest: () => {},
    setAccuracyToKilometer: () => {},
    reverseGeocode: () => Promise.resolve(global.config?.runsInApp && global.__scritaSystem ? [] : [{ locality: "Tokyo", country: "Japan" }])
  };
  const ScriptableUUID = {
    string: () => "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, c => {
      const r = Math.random() * 16 | 0;
      return (c === "x" ? r : (r & 0x3 | 0x8)).toString(16).toUpperCase();
    })
  };
  class ScriptableData {
    constructor(raw) { this._raw = String(raw ?? ""); }
    static fromString(s) { return new ScriptableData(s); }
    static fromBase64String(b) { return new ScriptableData(b); }
    toRawString() { return this._raw; }
    toBase64String() { return this._raw; }
  }

  global.Color = Color;
  global.Size = Size;
  global.Point = Point;
  global.Rect = Rect;
  global.Font = Font;
  global.LinearGradient = LinearGradient;
  global.SFSymbol = SFSymbol;
  global.Path = Path;
  global.DrawContext = DrawContext;
  global.ListWidget = ListWidget;
  global.Request = Request;
  global.Keychain = Keychain;
  global.FileManager = FileManager;
  global.CalendarEvent = CalendarEvent;
  global.Reminder = Reminder;
  global.Device = Device;
  global.DateFormatter = DateFormatter;
  global.RelativeDateTimeFormatter = RelativeDateTimeFormatter;
  global.Script = Script;
  global.Widget = Widget;
  global.Image = ScriptableImage;
  global.Alert = Alert;
  global.UITable = UITable;
  global.UITableRow = UITableRow;
  global.UITableCell = UITableCell;
  global.Pasteboard = Pasteboard;
  global.Clipboard = Pasteboard;
  global.HapticFeedback = { light: () => systemRequest("haptic", {}, () => false) };
  global.Safari = Safari;
  global.WebView = WebView;
  global.Notification = Notification;
  global.Timer = Timer;
  global.Location = Location;
  global.UUID = ScriptableUUID;
  global.Data = ScriptableData;
  global.console = {
    log: (...a) => __emitLog("log", a),
    warn: (...a) => __emitLog("warn", a),
    error: (...a) => __emitLog("error", a),
    info: (...a) => __emitLog("log", a)
  };
  global.log = (...a) => __emitLog("log", a);
  global.logWarning = (...a) => __emitLog("warn", a);
  global.logError = (...a) => __emitLog("error", a);

  global.__scritaCollectResult = () => JSON.stringify({
    widget: __widgetOutput ? __widgetOutput._serialize() : null,
    canvases: __canvases,
    completed: __completed,
    files: __files,
    kv: __kv
  });
})(this);
"""#
}
