<div align="center">

<img src="App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="96" height="96" alt="Scrita Icon" />

# Scrita

**轻量级原生 iOS 桌面组件工作室 · AI 驱动 · 兼容 Scriptable**

*Nothing × Lovable 暖纸极简美学 · 实时交互预览 · 零配置导出桌面与 Scriptable*

[![iOS 17+](https://img.shields.io/badge/iOS-17.0%2B-161615?style=flat-square&logo=apple)](https://github.com/liueggy/Scrita/releases)
[![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-D71921?style=flat-square&logo=swift&logoColor=white)](Packages/ScritaCore)
[![Version](https://img.shields.io/badge/Version-4.1.0-15803D?style=flat-square)](https://github.com/liueggy/Scrita/releases/tag/v4.1.0)
[![Tests](https://img.shields.io/badge/ScritaCore-65%20passed-22C55E?style=flat-square)](Packages/ScritaCore/Tests)

[下载最新 IPA](https://github.com/liueggy/Scrita/releases/latest) · [交互与隐私指南](Docs/InteractivePreview.zh-CN.md) · [报告问题](https://github.com/liueggy/Scrita/issues)

</div>

---

## 界面预览

<table>
  <tr>
    <td align="center" width="25%"><img src="Docs/screenshots/widgets.png" alt="组件库" /><br /><sub><b>组件库</b> · 实时离线缩略图</sub></td>
    <td align="center" width="25%"><img src="Docs/screenshots/studio.png" alt="工作台" /><br /><sub><b>AI 工作台</b> · 双层对话与换肤</sub></td>
    <td align="center" width="25%"><img src="Docs/screenshots/showcase.png" alt="真机展台" /><br /><sub><b>真机展台</b> · 6 尺寸与材质试看</sub></td>
    <td align="center" width="25%"><img src="Docs/screenshots/blueprint.png" alt="标尺网格" /><br /><sub><b>CAD 标尺</b> · 安全边距辅助线</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="33%"><img src="Docs/screenshots/code.png" alt="代码编辑器" /><br /><sub><b>Pro 代码编辑器</b> · Runestone 语法高亮</sub></td>
    <td align="center" width="33%"><img src="Docs/screenshots/templates.png" alt="模板库" /><br /><sub><b>模板库</b> · 9 套纯色点阵预设</sub></td>
    <td align="center" width="33%"><img src="Docs/screenshots/settings.png" alt="设置" /><br /><sub><b>模块化设置</b> · 支持全局检索</sub></td>
  </tr>
</table>

---

## 核心特性

- **双时代原生体验**：`iOS 26+` 自动启用官方 Liquid Glass，`iOS 17–18` 自动呈现暖纸/炭墨扁平卡片，无冗余材质开关。
- **全能工作台（Studio）**：
  - 实时渲染舞台 + CAD 安全边距标尺 + **iPhone 真机展台**（支持 `标准 / 着墨 / 通透` 三档材质与 6 种桌面底色）。
  - 全尺寸矩阵预览：`Small`、`Medium`、`Large`、`锁屏圆形`、`锁屏矩形`、`锁屏行内`。
  - **Runestone + Tree-sitter JS** 编辑器，内置符号快捷键盘、行号定位、报错一键跳转与 AI 修复。
- **AI 协作者 & 省 Token 体系**：
  - 支持任意 **OpenAI 兼容服务商**（BYOK、动态 `GET /models` 拉取、可见性筛选）与 **ChatGPT 套餐登录**。
  - **轻量 Skills 与本地知识库（RAG）**：可导入本地文档或开关预设风格规范，离线按关键词评分注入 Top 片段（严格控 Token）。
  - **对话内富媒体预览**：原生支持离线 **Mermaid 流程图**卡片与严格沙盒化的 **HTML 预览卡**。
  - **0-Token 换肤与补丁模式**：`<<< / === / >>>` 增量补丁更新，大幅减少消耗。
- **Scriptable 全量语法与交互覆盖**：
  - 内置 `JavaScriptCore` + `DrawContext` 运行时，覆盖 `ListWidget`、`WidgetStack`、`WidgetProgress`、`SFSymbol`、`Color.dynamic`（兼容字符串与对象）、`Font` 全字重、`FileManager`、`Keychain`、`Request`、`Alert`、`WebView`/`Safari`、系统能力按需授权，以及 **`Widget.preview()`** 与 `Script.setWidget()` 双模式。
  - 自动兼容第三方脚本的渐变渲染；默认模板与 UI 坚持零渐变纯色极简设计。
- **原生桌面组件扩展（`ScritaWidget.appex`）**：
  - 支持动态探测描述文件中的 **App Group**（适配第三方 P12 / 轻松签 / Feather / ESign）。
  - 无 App Group 时自动运行内置模板，自定义脚本亦可一键导出至 [Scriptable](https://scriptable.app)。

---

## 安装与使用

1. 前往 [Releases](https://github.com/liueggy/Scrita/releases/latest) 下载最新的 **`Scrita-unsigned.ipa`**。
2. 使用任意自签工具安装：**轻松签 / Feather / ESign / 巨魔（TrollStore）/ Sideloadly / AltStore / SideStore**。
   - 使用第三方付费 P12 证书签名时，请保留 **`ScritaWidget.appex`** 扩展以启用桌面与锁屏小组件。
3. 打开 Scrita → **设置 → AI 服务商**（或 **ChatGPT**）配置模型即可开始对话生成组件；未配置 AI 也可直接使用 **9 套内置模板**、**0-Token 换肤**、**主题/图标/接口工具**与**代码编辑器**。

---

## 项目结构

```text
Scrita/
├── App/                        # SwiftUI iOS 17+ 主应用
│   ├── DesignSystem/           # Nothing × Lovable 色彩、动效引擎与自适应表面
│   ├── Features/               # Widgets / Studio / Templates / Toolkit / Settings
│   ├── Runtime/                # JavaScriptCore 引擎、DrawContext、交互与系统授权
│   └── Services/               # 状态持久化、Keychain、WidgetBridge、日志
├── WidgetExtension/            # 原生 WidgetKit 扩展 (ScritaWidget.appex)
├── Packages/ScritaCore/        # 纯 Swift 核心包（模型、IR、JS Shim、RAG、AI 客户端）
├── AppUITests/                 # 自动化模拟器 UI 快照测试
├── Docs/                       # 使用指南与真实模拟器截图
└── .github/workflows/          # macOS CI 构建、截图导出与 Release 自动发布
```

---

## 本地测试

核心包 `ScritaCore` 可在 Linux 或 macOS 上独立运行测试（需要 Node.js 22+ 用于 JS Bridge 校验）：

```bash
swift test --package-path Packages/ScritaCore
```

在浏览器中快速体验内置模板 Playground：

```bash
Tools/Preview/build.sh
```

---

## 致谢与维护说明

- 编辑器引擎基于 [simonbs/Runestone](https://github.com/simonbs/Runestone) 与 `TreeSitterJavaScriptRunestone`。
- 脚本生态兼容 [Scriptable](https://scriptable.app)。
- 项目已完成既定功能与商业级 UI/UX 重构，自 **`v4.1.0`** 起进入稳定维护阶段（不再高频迭代）。欢迎按需 Fork 或二开。
