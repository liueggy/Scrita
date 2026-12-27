import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct PreviewRequest: Decodable, Sendable {
    let url: URL
    let method: String
    let headers: [String: String]
    let body: String?
    let timeout: Double?
    let image: Bool?

    private static let tokenBytes = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!#$%&'*+-.^_`|~".utf8)

    func build(limit: TimeInterval) -> URLRequest? {
        guard PreviewLink.isWeb(url),
              ["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"].contains(method),
              headers.count <= 64, (body?.utf8.count ?? 0) <= 2_097_152 else { return nil }
        var req = URLRequest(url: url, timeoutInterval: max(0.1, min(limit, timeout ?? limit)))
        req.httpMethod = method
        for (name, value) in headers {
            guard !name.isEmpty, name.utf8.count <= 128,
                  name.utf8.allSatisfy({ Self.tokenBytes.contains($0) }),
                  value.utf8.count <= 16_384, !value.utf8.contains(where: { $0 < 32 || $0 == 127 }),
                  !["host", "content-length", "transfer-encoding", "connection", "proxy-authorization"].contains(name.lowercased())
            else { return nil }
            req.setValue(value, forHTTPHeaderField: name)
        }
        if let body, !body.isEmpty {
            guard method != "GET", method != "HEAD" else { return nil }
            req.httpBody = Data(body.utf8)
        }
        return req
    }
}

public struct PreviewResponse: Encodable, Sendable {
    public let statusCode: Int
    public let error: String?
    public let headers: [String: String]
    public let body: String
    public let url: URL?

    init(statusCode: Int = 0, error: String? = nil, headers: [String: String] = [:], body: String = "", url: URL? = nil) {
        self.statusCode = statusCode
        self.error = error
        self.headers = headers
        self.body = body
        self.url = url
    }

    public var json: String {
        guard let data = try? JSONEncoder().encode(self) else { return #"{"statusCode":0,"error":"Encode failed"}"# }
        return String(decoding: data, as: UTF8.self)
    }
}

public struct PreviewTrace: Identifiable, Sendable {
    public let id = UUID()
    public let method: String
    public let host: String
    public let status: Int
    public let bytes: Int
    public let milliseconds: Int
    public let error: String?

    public var summary: String {
        let result = error ?? "HTTP \(status)"
        return "\(method) \(host) · \(result) · \(bytes) B · \(milliseconds) ms"
    }
}

/// A Studio owns an ephemeral cookie jar. Never uses the app/provider URLSession.
/// Fetch is synchronous only on the JS worker, never on the main actor.
public final class PreviewHTTP: @unchecked Sendable {
    // Share only the stateless connection pool. Each client supplies its own
    // cookies and per-task response buffer. No request cache or credential store.
    private static let pool = makeSession(.ephemeral)
    private let session: URLSession
    private let delegate: PreviewDelegate
    private let lock = NSLock()
    private var stores: [String: HTTPCookieStorage] = [:]

    private func cookieStorage(for url: URL) -> HTTPCookieStorage? {
        let origin = "\(url.host?.lowercased() ?? ""):\(url.port ?? 443)"
        lock.lock()
        defer { lock.unlock() }
        if let store = stores[origin] { return store }
        let store = URLSessionConfiguration.ephemeral.httpCookieStorage
        stores[origin] = store
        return store
    }

    public init() { (session, delegate) = Self.pool }

    init(configuration: URLSessionConfiguration) {
        (session, delegate) = Self.makeSession(configuration)
    }

    private static func makeSession(_ configuration: URLSessionConfiguration) -> (URLSession, PreviewDelegate) {
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let delegate = PreviewDelegate()
        return (URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil), delegate)
    }

    public func fetch(_ json: String, enabled: Bool, timeout: TimeInterval, run: PreviewRun,
                      trace: (PreviewTrace) -> Void) -> PreviewResponse {
        guard let input = try? JSONDecoder().decode(PreviewRequest.self, from: Data(json.utf8)),
              var request = input.build(limit: min(30, timeout)) else {
            let error = "请求无效，仅支持 HTTPS，请检查方法、请求头和正文"
            trace(PreviewTrace(method: "—", host: "—", status: 0, bytes: 0, milliseconds: 0, error: error))
            return PreviewResponse(error: error)
        }
        let started = Date()
        var bytes = 0
        func finish(_ result: PreviewResponse) -> PreviewResponse {
            trace(PreviewTrace(method: input.method, host: input.url.host ?? "—", status: result.statusCode,
                               bytes: bytes, milliseconds: Int(Date().timeIntervalSince(started) * 1000), error: result.error))
            return result
        }
        guard enabled else { return finish(PreviewResponse(error: "离线预览，请开启实时网络并手动运行")) }
        guard !run.isCancelled else { return finish(PreviewResponse(error: "已停止")) }
        let transfer = PreviewTransfer(store: cookieStorage(for: input.url))
        transfer.addCookies(to: &request)
        let task = session.dataTask(with: request)
        delegate.register(transfer, for: task)
        run.onCancel { task.cancel() }
        defer { run.onCancel(nil) }
        task.resume()
        guard transfer.done.wait(timeout: .now() + request.timeoutInterval) == .success else {
            task.cancel()
            return finish(PreviewResponse(error: "请求超时"))
        }
        // The serial delegate no longer writes after signalling completion.
        bytes = transfer.data.count
        if let error = transfer.failure { return finish(PreviewResponse(error: error)) }
        guard let http = task.response as? HTTPURLResponse else {
            return finish(PreviewResponse(error: "没有 HTTP 响应"))
        }
        transfer.storeCookies(from: http)
        var headers: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            guard let key = key as? String,
                  !["set-cookie", "set-cookie2"].contains(key.lowercased()) else { continue }
            headers[key] = String(describing: value)
        }
        let body = input.image == true ? transfer.data.base64EncodedString() : String(decoding: transfer.data, as: UTF8.self)
        return finish(PreviewResponse(statusCode: http.statusCode, headers: headers, body: body, url: http.url))
    }
}

private final class PreviewTransfer {
    let done = DispatchSemaphore(value: 0)
    let store: HTTPCookieStorage?
    var data = Data()
    var failure: String?

    init(store: HTTPCookieStorage?) { self.store = store }

    func storeCookies(from response: HTTPURLResponse) {
        guard let url = response.url, let fields = response.allHeaderFields as? [String: String] else { return }
        store?.setCookies(HTTPCookie.cookies(withResponseHeaderFields: fields, for: url),
                          for: url, mainDocumentURL: url)
    }

    func addCookies(to request: inout URLRequest) {
        guard let url = request.url, request.value(forHTTPHeaderField: "Cookie") == nil,
              let cookies = store?.cookies(for: url), !cookies.isEmpty else { return }
        for (field, value) in HTTPCookie.requestHeaderFields(with: cookies) {
            request.setValue(value, forHTTPHeaderField: field)
        }
    }
}

// URLSession serializes delegate callbacks. The lock protects registration
// from other workers, which can run concurrently with those callbacks.
private final class PreviewDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let maxBytes = 4 * 1024 * 1024
    private let lock = NSLock()
    private var transfers: [Int: PreviewTransfer] = [:]

    func register(_ transfer: PreviewTransfer, for task: URLSessionTask) {
        lock.lock()
        transfers[task.taskIdentifier] = transfer
        lock.unlock()
    }

    private func transfer(for task: URLSessionTask, remove: Bool = false) -> PreviewTransfer? {
        lock.lock()
        defer { lock.unlock() }
        if remove { return transfers.removeValue(forKey: task.taskIdentifier) }
        return transfers[task.taskIdentifier]
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive chunk: Data) {
        guard let transfer = transfer(for: dataTask), transfer.failure == nil else { return }
        guard chunk.count <= maxBytes - transfer.data.count else {
            transfer.failure = "响应超过 4 MiB"
            dataTask.cancel()
            return
        }
        transfer.data.append(chunk)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let transfer = transfer(for: task) else { completionHandler(nil); return }
        guard let from = task.originalRequest?.url, let to = request.url, PreviewLink.isWeb(to),
              from.host?.lowercased() == to.host?.lowercased(), (from.port ?? 443) == (to.port ?? 443) else {
            transfer.failure = "已阻止跨站重定向"
            completionHandler(nil)
            return
        }
        var redirected = request
        transfer.storeCookies(from: response)
        redirected.setValue(nil, forHTTPHeaderField: "Cookie")
        transfer.addCookies(to: &redirected)
        completionHandler(redirected)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let transfer = transfer(for: task, remove: true) else { return }
        if transfer.failure == nil, let error {
            let code = (error as NSError).code
            transfer.failure = code == NSURLErrorTimedOut ? "请求超时" : "网络错误 (\(code))"
        }
        transfer.done.signal()
    }
}
