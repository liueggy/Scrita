# Scrita

AI-powered native iOS studio (`iOS 17.0+`) for generating, debugging, previewing, and exporting [Scriptable](https://scriptable.app) widgets.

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

## Local Core Tests (Linux / macOS)
```bash
swift test --package-path Packages/ScritaCore
```
