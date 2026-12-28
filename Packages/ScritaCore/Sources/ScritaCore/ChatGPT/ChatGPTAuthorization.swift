import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// OpenAI's public, local OSS registration. OAuth credentials never enter an
/// editable provider, a script sandbox, chat history, or a workspace archive.
public enum ChatGPTError: Error, LocalizedError, Equatable {
    case browser, expired, invalidCallback, denied, invalidIdentity, invalidToken, noPermission
    case noModels, interrupted, storage, unsupported, rateLimit, request(Int), service

    public var errorDescription: String? {
        switch self {
        case .browser: return "系统认证窗口未能启动，请返回应用后重试。"
        case .expired: return "连接已失效，请重新登录这个 ChatGPT 账户。"
        case .invalidCallback: return "登录回调与本次请求不匹配，请重新登录。"
        case .denied: return "没有获得授权。已有账户保持不变。"
        case .invalidIdentity: return "无法验证账户身份，原有登录状态未更改。"
        case .invalidToken: return "未获得有效的访问凭据，请重新登录。"
        case .noPermission: return "当前账户没有授权使用 ChatGPT 套餐。请在设置中检查授权。"
        case .noModels: return "该账户暂无可用模型，请刷新列表或重新授权。"
        case .interrupted: return "回复没有完整结束，已保留原脚本。"
        case .storage: return "此安装无法使用钥匙串。请检查应用签名和钥匙串权限后重试。"
        case .unsupported: return "当前系统不支持安全认证。"
        case .rateLimit: return "已达到用量限制。请前往 ChatGPT 管理用量。"
        case .request(let code): return "ChatGPT 请求未完成（HTTP \(code)）。"
        case .service: return "连接 ChatGPT 失败，请检查网络后重试。"
        }
    }
}

extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    init?(base64URL raw: String) {
        guard !raw.isEmpty, raw.utf8.count % 4 != 1,
              raw.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) ||
                  (97...122).contains($0) || $0 == 45 || $0 == 95 }) else { return nil }
        let base = raw.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        self.init(base64Encoded: base + String(repeating: "=", count: (4 - base.utf8.count % 4) % 4))
    }
}

public struct ChatGPTAuthorization: Sendable {
    public static let issuer = "https://auth.openai.com"
    public static let resource = "https://api.openai.com/v1"
    public static let usage = URL(string: "https://chatgpt.com/settings/usage")!
    public static let grant = "chatgpt.tokens.use.direct"
    static let registration = "dynamic_agent_client"
    static let scopes = "openid profile email offline_access resource.invoke chatgpt.tokens.use.direct"
    public static let callbackPath = "/auth/callback"
    public let port: UInt16
    public let state: String
    public let nonce: String
    public let clientID: String?
    let hostID: String
    let verifier: String
    let challenge: String
    public var redirect: String { "http://127.0.0.1:\(port)" + Self.callbackPath }

    public static func makeHostID() -> String { "urn:uuid:" + UUID().uuidString.lowercased() }

    #if canImport(CryptoKit)
    public init(port: UInt16, hostID: String, clientID: String?) throws {
        func random() -> String {
            var generator = SystemRandomNumberGenerator()
            return Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }).base64URL
        }
        let verifier = random()
        try self.init(port: port, hostID: hostID, clientID: clientID, state: random(), nonce: random(),
                      verifier: verifier, challenge: Data(SHA256.hash(data: Data(verifier.utf8))).base64URL)
    }
    #endif

    init(port: UInt16, hostID: String, clientID: String?, state: String, nonce: String,
         verifier: String, challenge: String) throws {
        guard port != 0, hostID.hasPrefix("urn:uuid:"), UUID(uuidString: String(hostID.dropFirst(9))) != nil,
              !state.isEmpty, !nonce.isEmpty, !challenge.isEmpty, (43...128).contains(verifier.utf8.count),
              clientID.map(Self.validIssuedID) ?? true else { throw ChatGPTError.invalidCallback }
        self.port = port
        self.hostID = hostID
        self.clientID = clientID
        self.state = state
        self.nonce = nonce
        self.verifier = verifier
        self.challenge = challenge
    }

    private static func validIssuedID(_ value: String) -> Bool {
        (1...256).contains(value.utf8.count) && value != registration &&
            value.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) ||
                (97...122).contains($0) || $0 == 45 || $0 == 95 || $0 == 46 }
    }

    static func form(_ fields: [String: String]) -> String {
        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return fields.keys.sorted().map { key in
            let value = fields[key] ?? ""
            return key + "=" + (value.addingPercentEncoding(withAllowedCharacters: safe) ?? "")
        }.joined(separator: "&")
    }

    public func browserURL() throws -> URL {
        var query = [
            "client_id": clientID ?? Self.registration, "ext_agent_host_id": hostID,
            "response_type": "code", "redirect_uri": redirect, "scope": Self.scopes,
            "resource": Self.resource, "state": state, "nonce": nonce,
            "code_challenge_method": "S256", "code_challenge": challenge
        ]
        if clientID == nil { query["agent_name_hint"] = "Scrita" }
        // Leave hints out of URLs. The user chooses an account in the system
        // browser and we verify the resulting issuer, subject and client ID.
        guard let url = URL(string: Self.issuer + "/api/accounts/authorize?" + Self.form(query)) else {
            throw ChatGPTError.invalidCallback
        }
        return url
    }

    public struct Grant: Sendable {
        public let clientID: String
        let code: String
        fileprivate let boundState: String
    }

    /// Accept exactly one origin-form GET for this ephemeral IPv4 listener.
    /// No callback parameter or credential is reflected into a response page.
    public func callback(request: Data) throws -> Grant {
        guard request.count <= 16_384, let http = String(data: request, encoding: .utf8),
              http.hasSuffix("\r\n\r\n") else { throw ChatGPTError.invalidCallback }
        let lines = http.components(separatedBy: "\r\n")
        let first = lines[0].split(separator: " ")
        let hosts = lines.dropFirst().filter { $0.lowercased().hasPrefix("host:") }
        guard hosts.count == 1, hosts[0].dropFirst(5).trimmingCharacters(in: .whitespaces) == "127.0.0.1:\(port)",
              first.count == 3, first[0] == "GET", first[2] == "HTTP/1.1" || first[2] == "HTTP/1.0",
              first[1].hasPrefix(Self.callbackPath + "?"),
              let components = URLComponents(string: String(first[1]).replacingOccurrences(of: "+", with: "%20")),
              components.percentEncodedPath == Self.callbackPath, components.fragment == nil else {
            throw ChatGPTError.invalidCallback
        }
        var fields: [String: String] = [:]
        for item in components.queryItems ?? [] {
            guard fields[item.name] == nil else { throw ChatGPTError.invalidCallback }
            fields[item.name] = item.value ?? ""
        }
        guard fields["state"] == state else { throw ChatGPTError.invalidCallback }
        if fields["error"] != nil { throw ChatGPTError.denied }
        guard let code = fields["code"], (1...8192).contains(code.utf8.count),
              let issued = fields["client_id"] ?? clientID, Self.validIssuedID(issued),
              clientID == nil || clientID == issued else { throw ChatGPTError.invalidCallback }
        return Grant(clientID: issued, code: code, boundState: state)
    }

    func exchange(_ grant: Grant) throws -> String {
        guard state == grant.boundState, clientID == nil || clientID == grant.clientID else {
            throw ChatGPTError.invalidCallback
        }
        return Self.form([
            "grant_type": "authorization_code", "client_id": grant.clientID, "code": grant.code,
            "redirect_uri": redirect, "code_verifier": verifier, "resource": Self.resource
        ])
    }
}
