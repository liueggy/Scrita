import Foundation

public struct PreviewPrompt: Decodable, Identifiable, Sendable {
    public struct Field: Decodable, Sendable {
        public let placeholder: String
        public let value: String
        public let secure: Bool
    }
    public struct Action: Decodable, Sendable {
        public let title: String
        public let destructive: Bool
    }
    public let id = UUID()
    public let title: String
    public let message: String
    public let fields: [Field]
    public let actions: [Action]
    public let cancel: String?
    public let url: URL?
    // Never decoded from JS alert fields. Only native code can request this sheet.
    public private(set) var system: PreviewSystemRequest?

    public init(system: PreviewSystemRequest) {
        self.system = system
        title = system.accessTitle
        message = ""
        fields = []
        actions = []
        cancel = nil
        url = nil
    }

    public init(web: URL) {
        title = ""
        message = ""
        fields = []
        actions = []
        cancel = nil
        url = web
    }

    private enum CodingKeys: CodingKey { case title, message, fields, actions, cancel, url }

    public static func parse(_ json: String, allowWeb: Bool) -> Self? {
        guard json.utf8.count <= 65_536,
              let form = try? JSONDecoder().decode(Self.self, from: Data(json.utf8)),
              form.fields.count <= 12, form.actions.count <= 40 else { return nil }
        if let url = form.url {
            guard allowWeb, PreviewLink.isWeb(url), form.fields.isEmpty, form.actions.isEmpty else { return nil }
        }
        return form
    }
}

public enum PreviewLink: Equatable {
    case run([String: String])
    case web(URL)

    public static func isWeb(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host?.isEmpty == false &&
        url.user == nil && url.password == nil
    }

    public init?(_ raw: String) {
        guard let parts = URLComponents(string: raw), let url = parts.url else { return nil }
        if Self.isWeb(url) { self = .web(url); return }
        guard parts.scheme?.lowercased() == "scriptable",
              parts.host == "run" || ((parts.host ?? "").isEmpty && parts.path.split(separator: "/").first == "run")
        else { return nil }
        var params: [String: String] = [:]
        for item in parts.queryItems ?? [] { params[item.name] = item.value ?? "" }
        self = .run(params)
    }
}

/// One rendezvous per JS evaluation. Only the worker waits. Answers are matched
/// by prompt ID so dismissing an old sheet cannot answer a subsequent prompt.
public final class PreviewRun: @unchecked Sendable {
    private let condition = NSCondition()
    private var stopped = false
    private var pending: UUID?
    private var answer: String?
    private var interrupt: (() -> Void)?
    private let present: (@Sendable (PreviewPrompt) -> Void)?

    public init(present: (@Sendable (PreviewPrompt) -> Void)? = nil) {
        self.present = present
    }

    public var isCancelled: Bool {
        condition.lock()
        defer { condition.unlock() }
        return stopped
    }

    public func cancel() {
        condition.lock()
        stopped = true
        let cancelTask = interrupt
        condition.broadcast()
        condition.unlock()
        cancelTask?()
    }

    func onCancel(_ callback: (() -> Void)?) {
        condition.lock()
        interrupt = callback
        let alreadyStopped = stopped
        condition.unlock()
        if alreadyStopped { callback?() }
    }

    public func ask(_ prompt: PreviewPrompt, timeout: TimeInterval = 300) -> String {
        let cancelled = #"{"index":-1,"values":[]}"#
        guard let present else { return cancelled }
        condition.lock()
        guard !stopped, pending == nil else { condition.unlock(); return cancelled }
        pending = prompt.id
        answer = nil
        condition.unlock()
        present(prompt)
        condition.lock()
        defer { pending = nil; answer = nil; condition.unlock() }
        let deadline = Date().addingTimeInterval(timeout)
        while !stopped && answer == nil {
            if !condition.wait(until: deadline) { stopped = true }
        }
        return stopped ? cancelled : (answer ?? cancelled)
    }

    public func respond(to prompt: PreviewPrompt, index: Int, values: [String] = []) {
        condition.lock()
        defer { condition.unlock() }
        guard !stopped, pending == prompt.id, answer == nil else { return }
        let valid: Bool
        if prompt.system != nil {
            valid = index == 0 && values.count == 1
        } else {
            valid = (prompt.actions.indices.contains(index) || (prompt.url != nil && index == 0)) && values.count == prompt.fields.count
        }
        let response: [String: Any] = ["index": valid ? index : -1, "values": valid ? values : []]
        if let data = try? JSONSerialization.data(withJSONObject: response) {
            answer = String(decoding: data, as: UTF8.self)
            condition.signal()
        }
    }
}
