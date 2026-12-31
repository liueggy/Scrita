import WebKit
import XCTest

final class PreviewMediaTests: XCTestCase {
    @MainActor
    func testPreviewDeniesMediaWithoutPrompting() async throws {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = PreviewWebView.make(configuration: config)
        let delegate = try XCTUnwrap(view.uiDelegate)

        // Get a real WebKit frame from in-memory HTML. Exercise the installed
        // delegate directly, without contacting a site or accessing hardware.
        let ready = expectation(description: "Local preview frame")
        let probe = FrameProbe(ready: ready)
        view.navigationDelegate = probe
        view.loadHTMLString("<p>Preview</p>", baseURL: nil)
        // The first frame starts WebKit's content and networking processes.
        // Allow for a cold simulator without extending the permission deadline.
        await fulfillment(of: [ready], timeout: 45)
        let frame = try XCTUnwrap(probe.frame)
        let denied = expectation(description: "No media capture in previews")
        denied.expectedFulfillmentCount = 3
        for type: WKMediaCaptureType in [.microphone, .camera, .cameraAndMicrophone] {
            delegate.webView?(view, requestMediaCapturePermissionFor: frame.securityOrigin,
                              initiatedByFrame: frame, type: type) { decision in
                XCTAssertEqual(decision, .deny)
                denied.fulfill()
            }
        }
        await fulfillment(of: [denied], timeout: 5)
    }

    @MainActor
    private final class FrameProbe: NSObject, WKNavigationDelegate {
        let ready: XCTestExpectation
        var frame: WKFrameInfo?

        init(ready: XCTestExpectation) { self.ready = ready }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            if frame == nil {
                frame = action.sourceFrame
                ready.fulfill()
            }
            decisionHandler(.cancel)
        }
    }
}
