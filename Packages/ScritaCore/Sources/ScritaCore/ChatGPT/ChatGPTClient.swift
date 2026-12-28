import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct ChatGPTSession: Codable, Sendable {
    public let clientID: String
    public let identity: ChatGPTIdentity
    public let expiry: Date
    let scopes: Set<String>
    let access: String
    let refresh: String?
    let identityToken: String

    public var planEnabled: Bool { scopes.contains(ChatGPTAuthorization.grant) }
    public var needsRefresh: Bool { expiry.timeIntervalSinceNow < 90 }
}

struct ChatGPTTokenResponse: Decodable {
    let access_token: String
    let token_type: String
    let id_token: String?
    let refresh_token: String?
    let expires_in: Int
    let scope: String?

    func session(clientID: String, identity: ChatGPTIdentity, previous: ChatGPTSession?,
                 now: Date = Date()) throws -> ChatGPTSession {
        guard let id = id_token ?? previous?.identityToken, !id.isEmpty,
              token_type.lowercased() == "bearer", !access_token.isEmpty,
              access_token.utf8.count <= 65_536, access_token.utf8.allSatisfy({ (33...126).contains($0) }),
              expires_in > 0, previous == nil || (previous?.clientID == clientID &&
                  previous?.identity.subject == identity.subject) else { throw ChatGPTError.invalidToken }
        let scopes = scope.map { Set($0.split(separator: " ").map(String.init)) } ?? previous?.scopes ?? []
        return ChatGPTSession(clientID: clientID, identity: identity,
                              expiry: now.addingTimeInterval(TimeInterval(expires_in)),
                              scopes: scopes, access: access_token, refresh: refresh_token ?? previous?.refresh,
                              identityToken: id)
    }
}

private final class FixedOriginDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// Only these fixed OpenAI endpoints receive the login credentials. In
/// particular, never use the editable Chat Completions provider for this flow.
public final class ChatGPTClient: Sendable {
    private let http: URLSession
    enum Endpoint: String {
        case keys = "https://auth.openai.com/.well-known/jwks.json"
        case token = "https://auth.openai.com/api/accounts/oauth/token"
        case revoke = "https://auth.openai.com/api/accounts/oauth/revoke"
        case models = "https://api.openai.com/v1/models"
        case responses = "https://api.openai.com/v1/responses"
    }

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForResource = 240
        http = URLSession(configuration: configuration, delegate: FixedOriginDelegate(), delegateQueue: nil)
    }

    deinit { http.invalidateAndCancel() }

    static func request(_ endpoint: Endpoint, form: String? = nil, session: ChatGPTSession? = nil,
                        body: Data? = nil) throws -> URLRequest {
        var r = URLRequest(url: URL(string: endpoint.rawValue)!)
        r.timeoutInterval = endpoint == .responses ? 90 : 24
        r.setValue(ScritaBuild.userAgent, forHTTPHeaderField: "User-Agent")
        r.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        r.setValue(endpoint == .responses ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
        if endpoint == .models || endpoint == .responses {
            guard let session, session.planEnabled else { throw ChatGPTError.noPermission }
            guard session.expiry > Date() else { throw ChatGPTError.expired }
            r.setValue("Bearer " + session.access, forHTTPHeaderField: "Authorization")
        }
        switch endpoint {
        case .token, .revoke:
            guard let form else { throw ChatGPTError.invalidToken }
            r.httpMethod = "POST"
            r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            r.httpBody = Data(form.utf8)
        case .responses:
            guard let body else { throw ChatGPTError.interrupted }
            r.httpMethod = "POST"
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = body
        case .models, .keys: break
        }
        return r
    }

    static func check(_ response: URLResponse, data: Data? = nil) throws {
        guard let code = (response as? HTTPURLResponse)?.statusCode else { throw ChatGPTError.service }
        if (200..<300).contains(code) { return }
        if code == 401 { throw ChatGPTError.expired }
        if code == 403 { throw ChatGPTError.noPermission }
        if code == 429 || code == 402 { throw ChatGPTError.rateLimit }
        if code == 400, let data,
           let details = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           details["error"] as? String == "invalid_grant" { throw ChatGPTError.expired }
        throw ChatGPTError.request(code)
    }

    private func fetch(_ endpoint: Endpoint, form: String? = nil, session: ChatGPTSession? = nil) async throws -> Data {
        let r = try Self.request(endpoint, form: form, session: session)
        let (data, response) = try await http.data(for: r)
        try Task.checkCancellation()
        guard data.count <= 4_194_304 else { throw ChatGPTError.service }
        try Self.check(response, data: data)
        return data
    }

    public func login(_ attempt: ChatGPTAuthorization, grant: ChatGPTAuthorization.Grant,
                      expectedSubject: String?) async throws -> ChatGPTSession {
        let data = try await fetch(.token, form: attempt.exchange(grant))
        guard let tokens = try? JSONDecoder().decode(ChatGPTTokenResponse.self, from: data),
              let jwt = tokens.id_token else { throw ChatGPTError.invalidToken }
        let identity = try ChatGPTIdentity.verify(jwt, jwks: try await fetch(.keys), clientID: grant.clientID,
                                                  nonce: attempt.nonce, expectedSubject: expectedSubject)
        return try tokens.session(clientID: grant.clientID, identity: identity, previous: nil)
    }

    public func renew(_ session: ChatGPTSession) async throws -> ChatGPTSession {
        guard let token = session.refresh, !token.isEmpty else { throw ChatGPTError.expired }
        let data = try await fetch(.token, form: ChatGPTAuthorization.form([
            "grant_type": "refresh_token", "client_id": session.clientID,
            "refresh_token": token, "resource": ChatGPTAuthorization.resource
        ]))
        guard let tokens = try? JSONDecoder().decode(ChatGPTTokenResponse.self, from: data) else {
            throw ChatGPTError.invalidToken
        }
        var identity = session.identity
        if let jwt = tokens.id_token {
            identity = try ChatGPTIdentity.verify(jwt, jwks: try await fetch(.keys),
                                                 clientID: session.clientID, nonce: nil,
                                                 expectedSubject: session.identity.subject)
        }
        return try tokens.session(clientID: session.clientID, identity: identity, previous: session)
    }

    public func revoke(_ session: ChatGPTSession) async -> Bool {
        guard let token = session.refresh, !token.isEmpty else { return false }
        let form = ChatGPTAuthorization.form([
            "token": token, "token_type_hint": "refresh_token", "client_id": session.clientID
        ])
        for attempt in 0...1 {
            do {
                let data = try await fetch(.revoke, form: form)
                return data.isEmpty
            } catch ChatGPTError.request(let status) where status < 500 {
                return false
            } catch {
                if attempt == 0 { try? await Task.sleep(nanoseconds: 700_000_000) }
                if Task.isCancelled { return false }
            }
        }
        return false
    }

    static func catalog(_ data: Data) throws -> [AIModelItem] {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = json["models"] as? [[String: Any]] else { throw ChatGPTError.noModels }
        var seen = Set<String>()
        let models: [AIModelItem] = raw.compactMap { item in
            guard item["visibility"] as? String == "list", let slug = item["slug"] as? String,
                  !slug.isEmpty, seen.insert(slug).inserted else { return nil }
            return AIModelItem(id: slug, label: item["display_name"] as? String,
                               supportsVision: (item["input_modalities"] as? [String])?.contains("image"))
        }
        guard !models.isEmpty else { throw ChatGPTError.noModels }
        return models
    }

    public func models(for session: ChatGPTSession) async throws -> [AIModelItem] {
        try Self.catalog(try await fetch(.models, session: session))
    }

    func stream(_ payload: Data, session: ChatGPTSession,
                update: @escaping @Sendable (AIChatStreamSnapshot) -> Void) async throws -> ChatGPTStream {
        let r = try Self.request(.responses, session: session, body: payload)
        var stream = ChatGPTStream()
        #if canImport(Darwin)
        let (bytes, response) = try await http.bytes(for: r)
        try Self.check(response)
        for try await line in bytes.lines {
            try Task.checkCancellation()
            try stream.push(line, update: update)
            if stream.completed { break }
        }
        #else
        let (data, response) = try await http.data(for: r)
        try Self.check(response)
        for line in String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline) {
            try Task.checkCancellation()
            try stream.push(String(line), update: update)
            if stream.completed { break }
        }
        #endif
        guard stream.completed else { throw ChatGPTError.interrupted }
        return stream
    }
}
