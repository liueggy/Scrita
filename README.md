# Scrita

AI-powered native iOS studio (`iOS 17.0+`) for generating, debugging, previewing, and exporting [Scriptable](https://scriptable.app) widgets.

[应用内运行、登录和网络调试指南](Docs/InteractivePreview.zh-CN.md)

## Interactive Studio

Use **应用运行** to execute the app branch of a script. The refresh button runs the widget branch. Tap the preview to send widget actions or Scriptable run links. Forms support cancel, destructive actions, text fields and secure fields. The inspector shows redacted request metadata. Automatic renders are offline. Enable HTTPS for a trusted session in **运行设置**.

The **GitHub 账户** template demonstrates a token check, profile visibility, refresh and sign-out. **工具 → 接口** can test JSON requests and create a runnable widget without copying query strings, request header values or request bodies into the project.

## Lock screen and AI interactions

Use **对话 → 锁屏布局** to try the circular, rectangular and inline layouts without a provider. The nine built-in templates have dedicated monochrome layouts. The studio checks rendered content for common overflow and tap issues. Export to Scriptable for device installation.

**选方向** turns choices and notes into an editable draft. **AI 工具** lists supported actions, shows the exact diagnostic summary, and controls sharing and optional OpenAI-compatible function calling. The read-only `scrita_read` tool can retrieve local documentation and a permitted preview report. Enabling function calls can add a paid follow-up turn. `scrita_present` and plain `scrita-ui` blocks render native choice cards. Network access, form submission and script actions remain user-controlled. See the [Chinese guide](Docs/InteractivePreview.zh-CN.md) for the protocol and privacy details.

## Highlights
- **Dual-Era Native UI**: Automatically uses Apple's official Liquid Glass APIs on `iOS 26+` (`#available(iOS 26.0, *)`) and clean solid `InsetGrouped` controls on `iOS 17–18` — no manual glass toggle.
- **BYOK Multi-Provider AI**: OpenAI-compatible custom Base URLs, Keychain API key storage, live **`GET /models`** fetching, per-model visibility toggles, and a provider-grouped Model Picker inside the Studio composer.
- **Embedded Scriptable Preview**: `JavaScriptCore` runtime shim supporting `ListWidget`, `WidgetStack`, `DrawContext` (`UIGraphicsImageRenderer`), `Request`, `SFSymbol`, `config.widgetFamily`, `args.widgetParameter`, console/network logs, and one-tap AI error repair.
- **Pro Code Editor**: Powered by [`simonbs/Runestone`](https://github.com/simonbs/Runestone) and `TreeSitterJavaScriptRunestone`.
- **Direct Scriptable Export**: Security-scoped iCloud Drive `Scriptable` folder write + `scriptable:///open` / `run`, plus zero-config copy + `scriptable:///add` fallback.

## Project Layout
- `Packages/ScritaCore`: Pure Swift package (models, Scriptable Widget IR, JS shim, URL/code/prompt helpers, relaxed OpenAI-compatible client & SSE parser) testable on Linux (`swift test`).
- `App`: Native SwiftUI iOS 17+ application (`Scrita`).
- `AppUITests`: Automated Simulator screenshot tests.
- `project.yml`: XcodeGen specification.
- `.github/workflows/ios-ci.yml`: Automated `macos-26` CI running `ScritaCore` tests, UI screenshot tests, and unsigned `.ipa` packaging.

## Try the built-in templates in a browser

With Swift 5.9+ installed, run `Tools/Preview/build.sh` from the repository root and open `build/preview/index.html`. The single-file playground uses the package's JavaScript shim and nine templates. Append `?demo=lock` to try a guided offline chat that affects the running template. The web chat and GitHub account use local fixtures. It supports public exchange-rate and contribution lookups where browser CORS policy permits. It does not simulate the iOS SDK, WKWebView or native networking.

## Local Core Tests (Linux / macOS)

The bridge and loopback model suites use Node.js 22+ on PATH. Set `SCRITA_JS_RUNNER=bun` to run those same scenarios on JavaScriptCore through Bun.

```bash
swift test --package-path Packages/ScritaCore
```

Optional browser checks use Playwright with Chromium. After building the playground, run `node Tools/Preview/test.cjs` in an environment with the `playwright` package installed. Set `CHROMIUM_PATH` to use a local executable.
