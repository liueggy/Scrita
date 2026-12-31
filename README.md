<div align="center">

<img src="Docs/icons/Pearl.png" width="96" height="96" alt="Scrita App Icon" />

# Scrita

**原生 iOS 桌面组件工作室 · AI 驱动 · 兼容 Scriptable**

*沉浸式实时预览 · 全尺寸矩阵 · 零配置同步桌面与 Scriptable*

<p>
  <a href="https://github.com/liueggy/Scrita/releases/latest"><img src="https://img.shields.io/badge/Version-4.3.1-007AFF?style=flat-square" alt="Version 4.3.1" /></a>
  <img src="https://img.shields.io/badge/iOS-17.0%2B-1C1C1E?style=flat-square&logo=apple&logoColor=white" alt="iOS 17+" />
  <img src="https://img.shields.io/badge/Swift-5.9%2B-0A84FF?style=flat-square&logo=swift&logoColor=white" alt="Swift 5.9+" />
  <img src="https://github.com/liueggy/Scrita/actions/workflows/ios-ci.yml/badge.svg" alt="iOS CI" />
</p>

<p>
  <a href="https://github.com/liueggy/Scrita/releases/latest"><b>下载正式版 IPA</b></a> ·
  <a href="Docs/InteractivePreview.zh-CN.md">使用指南</a> ·
  <a href="https://github.com/liueggy/Scrita/issues">问题反馈</a>
</p>

</div>

---

## 界面预览

第一组截图来自[构建 18 的 iPhone 模拟器测试](https://github.com/liueggy/Scrita/actions/runs/52916322523)，使用示例对话和听写文本。首次使用请到「设置 → 语音输入」下载中文模型并允许使用麦克风。

<table>
  <tr>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/chat-markdown.png" alt="对话中的 Markdown 标题、引用、表格和任务列表" /><br />
      <sub><b>聊天排版</b><br />流式回答和历史消息都支持 Markdown</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/voice-recording.png" alt="输入框上方显示听写文字、声波和计时" /><br />
      <sub><b>长按说话</b><br />轻点打字，长按听写，松手填入草稿</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/voice-cancel.png" alt="上滑进入红色取消状态，松手保留原草稿" /><br />
      <sub><b>上滑取消</b><br />红色时松手取消，滑回可继续听写</sub>
    </td>
  </tr>
</table>

以下界面来自[构建 16 的 iPhone 模拟器测试](https://github.com/liueggy/Scrita/actions/runs/52663684262)。点开图片查看原图，或查阅[工作室与设置指南](Docs/InteractivePreview.zh-CN.md#从哪里调整功能)。

<table>
  <tr>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/settings.png" alt="设置首页" /><br />
      <sub><b>设置首页</b><br />四个常用入口和全部开关</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/studio.png" alt="工作室" /><br />
      <sub><b>工作室</b><br />会话、预览与运行状态</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/voice.png" alt="语音输入" /><br />
      <sub><b>语音输入</b><br />长按与上滑练习，不录音</sub>
    </td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/widgets.png" alt="组件库" /><br />
      <sub><b>组件库</b><br />搜索与筛选组件</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/templates.png" alt="模板库" /><br />
      <sub><b>模板库</b><br />先试用，再创建项目</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/lock.png" alt="锁屏向导" /><br />
      <sub><b>锁屏向导</b><br />选择尺寸和壁纸，可返回上一步</sub>
    </td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/code.png" alt="代码编辑器" /><br />
      <sub><b>代码编辑器</b><br />语法着色与行号</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/blueprint.png" alt="标尺网格" /><br />
      <sub><b>标尺网格</b><br />检查间距与边界</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="Docs/screenshots/showcase.png" alt="放大预览" /><br />
      <sub><b>放大预览</b><br />查看材质和背景</sub>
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
| **原生 iOS 体验** | 采用系统语义色与默认 iOS 蓝。`iOS 26+` 自动启用官方 Liquid Glass，`iOS 17–18` 保持清爽扁平卡片。组件本身仍可自由生成 Nothing / Lovable 等独立视觉风格。 |
| **工作室** | 点组件名称管理版本、参数和预览。点右上角齿轮打开设置，点预览旁的「离线」或「联网」管理本次运行。新对话可直接选方向、试锁屏或对比尺寸。 |
| **设置** | 常用功能包括语音输入、运行与联网、AI 工具和系统接口。点「全部开关」集中调整偏好，也能搜索「自动预览」直接开关。新会话默认值与当前会话选择分开保存。 |
| **AI 协作者** | 兼容任意 OpenAI 协议服务商（动态拉取模型、可见性筛选）与 ChatGPT 账号登录。内置离线 **Skills 与本地知识库（RAG）**、增量补丁更新（`<<< / === / >>>`）以及省 Token 模式。 |
| **聊天排版** | 对话、流式回答和展开的思考内容支持 Markdown 标题、列表、引用、表格与代码块。表格和长代码可以横滑，点代码块上的「复制」只取代码。 |
| **离线语音输入** | 轻点打字，长按说话，松手填入草稿。上滑取消，滑回继续。点波形可切换到「按住说话」。支持简体和繁体中文，首次使用按需下载模型。[设置、隐私与构建](Docs/VoiceInput.zh-CN.md) |
| **富媒体与编辑器** | 对话内支持离线 **Mermaid 流程图**与沙盒化 **HTML 预览**。集成 **Runestone + Tree-sitter JS** 编辑器，配备符号快捷栏、行号定位与诊断角标。 |
| **Scriptable 兼容** | 内置 `JavaScriptCore` + `DrawContext` 运行时，覆盖 `ListWidget`、`WidgetStack`、`WidgetProgress`、`SFSymbol`、`Color.dynamic`、`Font`、`FileManager`、`Keychain`、`Request`、`Alert`、`WebView` 及 `Widget.preview()` / `Script.setWidget()` 双模式。 |
| **桌面组件扩展** | 原生 `ScritaWidget.appex` 支持动态探测 **App Group**（适配第三方 P12 / 轻松签 / Feather / ESign）；未配置时自动运行内置模板，也可一键导出至 [Scriptable](https://scriptable.app)。 |

---

## 安装与开始使用

1. 从 [最新 Release](https://github.com/liueggy/Scrita/releases/latest) 下载 `Scrita-unsigned.ipa`，支持 iOS 17 及以上版本。中文语音模型在应用内按需下载。
2. 覆盖安装前，先到「设置 → 备份与缓存」导出项目。用轻松签、Feather、ESign、Sideloadly、AltStore 或 SideStore 等兼容工具为主应用和 `ScritaWidget.appex` 扩展签名。保留扩展才能使用桌面和锁屏小组件。
3. 打开「服务器监控」，在「快速开始」中试用锁屏布局向导或对比组件尺寸。这些操作、代码编辑与模板预览都无需配置模型。
4. 使用 AI 前，到「设置 → ChatGPT」授权，或到「设置 → AI 服务商」添加模型。若应用提示钥匙串不可写，新的 ChatGPT 登录状态只在本次运行有效。
5. 听写前，可先到「设置 → 语音输入」练习长按和上滑，不会启动录音。下载中文模型并授权麦克风后，长按输入框说话。松手只填入草稿，确认内容后再点发送。

---

<details>
<summary><b>项目结构与本地测试</b></summary>

```text
Scrita/
├── App/                        # SwiftUI iOS 17+ 主应用
│   ├── DesignSystem/           # 原生语义色彩、动效与自适应表面
│   ├── Features/               # Widgets / Studio / Templates / Toolkit / Settings
│   ├── Runtime/                # JavaScriptCore 引擎、DrawContext、交互与系统授权
│   ├── Voice/                  # 输入手势、语音识别与本机模型管理
│   └── Services/               # 状态持久化、Keychain、WidgetBridge、日志
├── WidgetExtension/            # 原生 WidgetKit 扩展 (ScritaWidget.appex)
├── Packages/ScritaCore/        # 纯 Swift 核心包（模型、IR、JS Shim、RAG、AI 客户端）
├── Design/StarIcons/Layers/    # 四款图标的分层原图（不打进 IPA）
├── AppUITests/                 # 自动化模拟器 UI 快照测试
├── Docs/                       # 使用指南与模拟器截图
└── .github/workflows/          # macOS CI 构建、截图导出与 Release 自动发布
```

聊天界面使用 [swift-cmark](https://github.com/swiftlang/swift-cmark) 本地解析 Markdown，[许可声明](App/Resources/MarkdownLicenses.txt) 随主应用分发。正文中的网络图片只显示描述，网页链接由用户点击打开。组件扩展不链接聊天解析器。

iOS 工程使用 XcodeGen 和 rustup。首次运行 `xcodegen generate` 会从固定版本的 TinyASR 源码生成静态 XCFramework，详见[构建说明](Docs/VoiceInput.zh-CN.md#构建)。

在 Linux 或 macOS 上独立运行核心包单元测试（需 Node.js 22+）：

```bash
swift test --package-path Packages/ScritaCore
```

</details>

---

<div align="center">
  <sub>基于 <a href="https://github.com/simonbs/Runestone">Runestone</a> 与 <a href="https://scriptable.app">Scriptable</a> 生态构建 · 自 v4.1 起进入稳定维护阶段，欢迎按需 Fork 或二开。</sub>
</div>
