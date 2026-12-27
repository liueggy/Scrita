import XCTest
@testable import ScritaCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private final class PreviewFixture: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        guard let url = request.url else { return }
        let data: Data
        switch url.path {
        case "/slow": return
        case "/large": data = Data(repeating: 1, count: 4 * 1024 * 1024 + 1)
        case "/image": data = Data([1, 2, 3])
        case "/me": data = Data((request.value(forHTTPHeaderField: "Cookie") ?? "").utf8)
        default: data = Data(#"{"ok":true}"#.utf8)
        }
        let response = HTTPURLResponse(url: url, statusCode: url.path == "/denied" ? 401 : 200,
                                       httpVersion: nil, headerFields: ["X-Mode": "test", "Set-Cookie": "session=fixture; Path=/; Secure; HttpOnly"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}

final class PreviewRuntimeTests: XCTestCase {
    private func transport() -> PreviewHTTP {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PreviewFixture.self]
        return PreviewHTTP(configuration: config)
    }

    private func request(_ path: String, image: Bool = false) -> String {
        #"{"url":"https://example.org/\#(path)","method":"GET","headers":{},"image":\#(image)}"#
    }

    func testValidationsAndOfflineMode() throws {
        let http = transport()
        let run = PreviewRun()
        let blocked = http.fetch(request("data?secret=private"), enabled: false, timeout: 4, run: run) {
            XCTAssertFalse($0.summary.contains("private"))
            XCTAssertEqual($0.host, "example.org")
        }
        XCTAssertNotNil(blocked.error)
        let invalid = [
            #"{"url":"file:///etc/passwd","method":"GET","headers":{}}"#,
            #"{"url":"http://example.org","method":"GET","headers":{}}"#,
            #"{"url":"https://foo:secret@example.org","method":"GET","headers":{}}"#,
            #"{"url":"https://example.org","method":"CONNECT","headers":{}}"#,
            #"{"url":"https://example.org","method":"GET","headers":{"Host":"bad.example"}}"#,
            #"{"url":"https://example.org","method":"GET","headers":{"X":"bad\r\nheader"}}"#
        ]
        for raw in invalid {
            XCTAssertNotNil(http.fetch(raw, enabled: true, timeout: 1, run: run) { _ in }.error)
        }
        let input = #"{"url":"https://example.org/login","method":"POST","headers":{"Authorization":"Bearer fixture"},"timeout":100,"body":"{}"}"#
        let req = try XCTUnwrap(try JSONDecoder().decode(PreviewRequest.self, from: Data(input.utf8)).build(limit: 5))
        XCTAssertEqual(req.timeoutInterval, 5)
        XCTAssertEqual(req.httpBody, Data("{}".utf8))
        XCTAssertEqual(req.value(forHTTPHeaderField: "Authorization"), "Bearer fixture")
    }

    func testHTTPResponseImagesLimitsAndTimeout() {
        let http = transport()
        func fetch(_ path: String, image: Bool = false, timeout: Double = 2) -> PreviewResponse {
            http.fetch(request(path, image: image), enabled: true, timeout: timeout, run: PreviewRun()) { _ in }
        }
        let result = fetch("denied")
        XCTAssertEqual(result.statusCode, 401)
        XCTAssertNil(result.error)
        XCTAssertEqual(result.body, #"{"ok":true}"#)
        XCTAssertEqual(result.headers.first(where: { $0.key.lowercased() == "x-mode" })?.value, "test")
        XCTAssertFalse(result.json.contains("session=fixture"))
        XCTAssertEqual(fetch("image", image: true).body, "AQID")
        XCTAssertEqual(fetch("large").error, "响应超过 4 MiB")
        XCTAssertEqual(fetch("slow", timeout: 0.15).error, "请求超时")
    }

    func testCookieIsolation() {
        let first = transport()
        func fetch(_ client: PreviewHTTP, _ path: String) -> String {
            client.fetch(request(path), enabled: true, timeout: 2, run: PreviewRun()) { _ in }.body
        }
        _ = fetch(first, "login")
        XCTAssertTrue(fetch(first, "me").contains("session=fixture"))
        XCTAssertEqual(fetch(transport(), "me"), "")
        let alternate = request("me").replacingOccurrences(of: "example.org", with: "example.org:9443")
        XCTAssertEqual(first.fetch(alternate, enabled: true, timeout: 2, run: PreviewRun()) { _ in }.body, "")
    }

    func testConcurrentResponsesStayWithTheirTasks() {
        let http = transport()
        DispatchQueue.concurrentPerform(iterations: 16) { index in
            let image = index.isMultiple(of: 2)
            let raw = request(image ? "image" : "denied", image: image)
            let result = http.fetch(raw, enabled: true, timeout: 3, run: PreviewRun()) { _ in }
            XCTAssertEqual(result.statusCode, image ? 200 : 401)
            XCTAssertEqual(result.body, image ? "AQID" : #"{"ok":true}"#)
        }
    }

    func testNetworkCancellation() {
        let run = PreviewRun()
        let http = transport()
        let started = Date()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) { run.cancel() }
        let response = http.fetch(request("slow"), enabled: true, timeout: 3, run: run) { _ in }
        XCTAssertNotNil(response.error)
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
    }

    func testLinksAndWebPermission() throws {
        XCTAssertEqual(PreviewLink("scriptable:///run/demo?name=a%20b&name=last&blank"), .run(["name":"last", "blank":""]))
        XCTAssertEqual(PreviewLink("scriptable:///run/demo"), .run([:]))
        XCTAssertNil(PreviewLink("scriptable:///add?code=secret"))
        XCTAssertNil(PreviewLink("javascript:alert(0)"))
        XCTAssertNil(PreviewLink("https://example.org@other.org"))
        let page = #"{"url":"https://example.org","title":"","message":"","fields":[],"actions":[]}"#
        XCTAssertNil(PreviewPrompt.parse(page, allowWeb: false))
        XCTAssertEqual(PreviewPrompt.parse(page, allowWeb: true)?.url?.host, "example.org")
        XCTAssertNil(PreviewPrompt.parse(page.replacingOccurrences(of: "https", with: "file"), allowWeb: true))
    }

    private let form = #"{"title":"Test","message":"","fields":[{"placeholder":"Password","secure":true,"value":""}],"actions":[{"title":"OK","destructive":false}]}"#

    func testPromptAnswerDismissalAndCancellation() throws {
        let prompt = try XCTUnwrap(PreviewPrompt.parse(form, allowWeb: false))
        let old = try XCTUnwrap(PreviewPrompt.parse(form, allowWeb: false))
        let semaphore = DispatchSemaphore(value: 0)
        let run = PreviewRun { _ in semaphore.signal() }
        DispatchQueue.global().async {
            semaphore.wait()
            run.respond(to: old, index: 0, values: ["stale"])
            run.respond(to: prompt, index: 0, values: ["chosen"])
            run.respond(to: prompt, index: -1)
        }
        let response = run.ask(prompt, timeout: 1)
        XCTAssertTrue(response.contains("chosen"))
        XCTAssertFalse(response.contains("stale"))
        DispatchQueue.global().async {
            semaphore.wait()
            run.respond(to: old, index: -1, values: ["not submitted"])
        }
        XCTAssertFalse(run.ask(old, timeout: 1).contains("not submitted"))
        XCTAssertFalse(run.isCancelled)
        DispatchQueue.global().async { semaphore.wait(); run.cancel() }
        XCTAssertTrue(run.ask(prompt, timeout: 1).contains("-1"))
        XCTAssertTrue(run.isCancelled)
        let idle = PreviewRun { _ in }
        XCTAssertTrue(idle.ask(old, timeout: 0.01).contains("-1"))
        XCTAssertTrue(idle.isCancelled)
    }
}
