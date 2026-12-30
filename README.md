<div align="center">

<img src="Docs/icons/Pearl.png" width="96" height="96" alt="Scrita App Icon" />

# Scrita

**原生 iOS 桌面组件工作室 · AI 驱动 · 兼容 Scriptable**

*沉浸式实时预览 · 全尺寸矩阵 · 零配置同步桌面与 Scriptable*

<p>
  <a href="https://github.com/liueggy/Scrita/releases/latest"><img src="https://img.shields.io/badge/Version-4.2.0-007AFF?style=flat-square" alt="Version 4.2.0" /></a>
  <img src="https://img.shields.io/badge/iOS-17.0%2B-1C1C1E?style=flat-square&logo=apple&logoColor=white" alt="iOS 17+" />
  <img src="https://img.shields.io/badge/Swift-5.9%2B-0A84FF?style=flat-square&logo=swift&logoColor=white" alt="Swift 5.9+" />
  <img src="https://github.com/liueggy/Scrita/actions/workflows/ios-ci.yml/badge.svg" alt="iOS CI" />
</p>

<p>
  <a href="https://github.com/liueggy/Scrita/releases/latest"><b>下载最新 IPA</b></a> ·
  <a href="Docs/InteractivePreview.zh-CN.md">使用指南</a> ·
  <a href="https://github.com/liueggy/Scrita/issues">问题反馈</a>
</p>

</div>

---

## 界面预览

下图为此前版本。测试分支的[工作室与设置入口](Docs/InteractivePreview.zh-CN.md#从哪里调整功能)已调整，正式版下载仍指向最新 Release。

<table>
  <tr>
    <td align="center" width="25%">
      <img src="Docs/screenshots/widgets.png" alt="组件库" /><br />
      <sub><b>组件库</b><br />实时缩略图 · 左滑直删</sub>
    </td>
    <td align="center" width="25%">
      <img src="Docs/screenshots/studio.png" alt="沉浸工作台" /><br />
      <sub><b>沉浸工作台</b><br />极简操作 · 深浅色自适应</sub>
    </td>
    <td align="center" width="25%">
      <img src="Docs/screenshots/showcase.png" alt="真机展台" /><br />
      <sub><b>真机展台</b><br />6 尺寸 · 材质与底色试看</sub>
    </td>
    <td align="center" width="25%">
      <img src="Docs/screenshots/blueprint.png" alt="CAD 标尺" /><br />
      <sub><b>CAD 标尺</b><br />安全边距与像素辅助线</sub>
    </td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/code.png" alt="代码编辑器" /><br />
      <sub><b>代码编辑器</b> · Runestone + Tree-sitter JS</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/templates.png" alt="模板库" /><br />
      <sub><b>模板库</b> · 9 套纯色点阵 / 极简预设</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/settings.png" alt="设置中心" /><br />
      <sub><b>设置中心</b> · 全局搜索 · 图标与主题切换</sub>
    </td>
  </tr>
</table>

---

## 四款应用图标

在 **设置 → 外观与操作 → 应用图标** 中可随时切换以下图标（默认使用 **珍珠**）：

<div align="center">
<table>
  <tr>
    <td align="center" width="120"><img src="Docs/icons/Pearl.png" width="56" height="56" alt="Pearl" /><br /><sub><b>珍珠</b> · 默认</sub></td>
    <td align="center" width="120"><img src="Docs/icons/Dawn.png" width="56" height="56" alt="Dawn" /><br /><sub><b>晨曦</b></sub></td>
    <td align="center" width="120"><img src="Docs/icons/Dusk.png" width="56" height="56" alt="Dusk" /><br /><sub><b>暮色</b></sub></td>
    <td align="center" width="120"><img src="Docs/icons/Tide.png" width="56" height="56" alt="Tide" /><br /><sub><b>潮汐</b></sub></td>
  </tr>
</table>
</div>

---

## 核心特性

| 维度 | 亮点 |
| :--- | :--- |
| **原生 iOS 体验** | 采用系统语义色与默认 iOS 蓝；`iOS 26+` 自动启用官方 Liquid Glass，`iOS 17–18` 保持清爽扁平卡片。组件本身仍可自由生成 Nothing / Lovable 等独立视觉风格。 |
| **工作室** | 点组件名称管理版本、参数和预览。点右上角齿轮打开设置，点预览旁的「离线」或「联网」管理本次运行。新对话可直接选方向、试锁屏或对比尺寸。 |
| **设置** | 常用功能包括语音输入、运行与联网、AI 工具和系统接口。点「全部开关」集中调整偏好，也能搜索「自动预览」直接开关。新会话默认值与当前会话选择分开保存。 |
| **AI 协作者** | 兼容任意 OpenAI 协议服务商（动态拉取模型、可见性筛选）与 ChatGPT 账号登录；内置离线 **Skills 与本地知识库（RAG）**、增量补丁更新（`<<< / === / >>>`）以及省 Token 模式。 |
| **离线语音输入（测试分支）** | 长按对话输入框说话，松手填入草稿，上滑松手取消。支持中文简繁体，首次使用按需下载模型。[设置、隐私与构建](Docs/VoiceInput.zh-CN.md) |
| **富媒体与编辑器** | 对话内支持离线 **Mermaid 流程图**与沙盒化 **HTML 预览**；集成 **Runestone + Tree-sitter JS** 编辑器，配备符号快捷栏、行号定位与诊断角标。 |
| **Scriptable 兼容** | 内置 `JavaScriptCore` + `DrawContext` 运行时，覆盖 `ListWidget`、`WidgetStack`、`WidgetProgress`、`SFSymbol`、`Color.dynamic`、`Font`、`FileManager`、`Keychain`、`Request`、`Alert`、`WebView` 及 `Widget.preview()` / `Script.setWidget()` 双模式。 |
| **桌面组件扩展** | 原生 `ScritaWidget.appex` 支持动态探测 **App Group**（适配第三方 P12 / 轻松签 / Feather / ESign）；未配置时自动运行内置模板，也可一键导出至 [Scriptable](https://scriptable.app)。 |

---

## 安装与开始使用

1. 前往 [Releases](https://github.com/liueggy/Scrita/releases/latest) 下载最新的 **`Scrita-unsigned.ipa`**。
2. 使用 **轻松签 / Feather / ESign / TrollStore / Sideloadly / AltStore / SideStore** 签名安装。
   - 使用付费 P12 证书时，请保留 **`ScritaWidget.appex`** 扩展以启用桌面与锁屏小组件。
3. 打开 **设置 → AI 服务商**（或 **ChatGPT**）配置模型即可开始对话制作组件；不配置 AI 也能直接使用 **9 套内置模板**、**代码编辑器**与**导出功能**。

---

<details>
<summary><b>项目结构与本地测试</b></summary>

```text
Scrita/
├── App/                        # SwiftUI iOS 17+ 主应用
│   ├── DesignSystem/           # 原生语义色彩、动效与自适应表面
│   ├── Features/               # Widgets / Studio / Templates / Toolkit / Settings
│   ├── Runtime/                # JavaScriptCore 引擎、DrawContext、交互与系统授权
│   └── Services/               # 状态持久化、Keychain、WidgetBridge、日志
├── WidgetExtension/            # 原生 WidgetKit 扩展 (ScritaWidget.appex)
├── Packages/ScritaCore/        # 纯 Swift 核心包（模型、IR、JS Shim、RAG、AI 客户端）
├── Design/StarIcons/Layers/    # 四款图标的分层原图（不打进 IPA）
├── AppUITests/                 # 自动化模拟器 UI 快照测试
├── Docs/                       # 使用指南与模拟器截图
└── .github/workflows/          # macOS CI 构建、截图导出与 Release 自动发布
```

此分支的 iOS 工程使用 XcodeGen 和 rustup。首次运行 `xcodegen generate` 会从固定版本的 TinyASR 源码生成静态 XCFramework，详见[构建说明](Docs/VoiceInput.zh-CN.md#构建)。

在 Linux 或 macOS 上独立运行核心包单元测试（需 Node.js 22+）：

```bash
swift test --package-path Packages/ScritaCore
```

</details>

---

<div align="center">
  <sub>基于 <a href="https://github.com/simonbs/Runestone">Runestone</a> 与 <a href="https://scriptable.app">Scriptable</a> 生态构建 · 自 v4.1 起进入稳定维护阶段，欢迎按需 Fork 或二开。</sub>
</div>
