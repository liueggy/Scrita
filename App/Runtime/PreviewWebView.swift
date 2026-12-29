import WebKit

/// Dictation permission belongs to the native composer. A script's web page
/// or assistant preview must not even prompt for media capture. Without a UI
/// delegate WebKit's default decision is .prompt.
@MainActor
final class PreviewWebView: NSObject, WKUIDelegate {
    // WKWebView.uiDelegate is weak.
    private static let mediaDelegate = PreviewWebView()

    static func make(configuration: WKWebViewConfiguration) -> WKWebView {
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.uiDelegate = mediaDelegate
        return view
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void) {
        decisionHandler(.deny)
    }
}
