import XCTest
@testable import ScritaCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(CryptoKit)
import CryptoKit
#endif

final class ChatGPTTests: XCTestCase {
    private let identity = ChatGPTIdentity(subject: "subject1", email: nil, name: "Fixture")
    private let scopes = "openid profile email offline_access resource.invoke chatgpt.tokens.use.direct"

    private func authorization(existing: String? = nil, state: String = "opaque") throws -> ChatGPTAuthorization {
        try .init(port: 52123, hostID: ChatGPTAuthorization.makeHostID(), clientID: existing,
                  state: state, nonce: "nonce", verifier: String(repeating: "A", count: 43), challenge: "challenge")
    }

    private func request(_ params: String, host: String = "127.0.0.1:52123", path: String = "/auth/callback") -> Data {
        Data("GET \(path)?\(params) HTTP/1.1\r\nHost: \(host)\r\nAccept: */*\r\n\r\n".utf8)
    }

    private func response(_ granted: String?, token: String = "fixture", refresh: String? = "refresh-fixture",
                          idToken: String? = "test-only") -> ChatGPTTokenResponse {
        ChatGPTTokenResponse(access_token: token, token_type: "Bearer", id_token: idToken,
                             refresh_token: refresh, expires_in: 3600, scope: granted)
    }

    func testRegistrationAndReturningCallback() throws {
        let new = try authorization()
        let url = try new.browserURL()
        let fields = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let query = Dictionary(uniqueKeysWithValues: fields.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(url.host, "auth.openai.com")
        XCTAssertEqual(url.path, "/api/accounts/authorize")
        XCTAssertEqual(query["client_id"], "dynamic_agent_client")
        XCTAssertEqual(query["agent_name_hint"], "Scrita")
        XCTAssertEqual(query["redirect_uri"], "http://127.0.0.1:52123/auth/callback")
        XCTAssertEqual(query["scope"], scopes)
        XCTAssertEqual(query["code_challenge_method"], "S256")
        XCTAssertNil(query["code_verifier"])
        let grant = try new.callback(request: request("state=opaque&code=test%2B%26%3D&client_id=oaiapp_123"))
        let form = try new.exchange(grant)
        XCTAssertTrue(form.contains("code=test%2B%26%3D"))
        XCTAssertTrue(form.contains("client_id=oaiapp_123"))
        XCTAssertFalse(form.contains("dynamic_agent_client"))
        XCTAssertFalse(form.contains("secret"))
        let returning = try authorization(existing: "oaiapp_123", state: "again")
        XCTAssertFalse(try returning.browserURL().absoluteString.contains("agent_name_hint"))
        XCTAssertThrowsError(try returning.exchange(grant))
        let next = try returning.callback(request: request("state=again&code=123"))
        XCTAssertEqual(next.clientID, grant.clientID)
        XCTAssertThrowsError(try returning.callback(request: request("state=again&code=1&client_id=other")))
    }

    func testCallbackRejectsForeignHostAndInvalidState() throws {
        let attempt = try authorization()
        let good = "code=1&client_id=oaiapp_test&state=opaque"
        for invalid in [
            request(good, host: "localhost:52123"), request(good, host: "127.0.0.1:1"),
            request(good, path: "/callback"), request(good + "&state=opaque"), request(good + "&code=second"),
            request("state=wrong&code=1&client_id=oaiapp_test"), request("state=opaque&code=1"),
            request("code=1&state=opaque&client_id=dynamic_agent_client"), request("state=opaque&code=&client_id=c")
        ] { XCTAssertThrowsError(try attempt.callback(request: invalid)) }
        XCTAssertThrowsError(try attempt.callback(request: request("state=opaque&error=access_denied"))) {
            XCTAssertEqual($0 as? ChatGPTError, .denied)
        }
        XCTAssertThrowsError(try attempt.callback(request: request("state=wrong&error=access_denied"))) {
            XCTAssertEqual($0 as? ChatGPTError, .invalidCallback)
        }
    }

    func testIdentityBindingAndExpiry() throws {
        var claims: [String: Any] = ["sub": "s1", "iss": ChatGPTAuthorization.issuer, "aud": "app",
                                     "nonce": "n", "iat": 100, "exp": 300, "email_verified": false, "email": "invalid"]
        func checked() throws -> ChatGPTIdentity {
            try ChatGPTIdentity.validateClaims(JSONSerialization.data(withJSONObject: claims),
                                                clientID: "app", nonce: "n", expectedSubject: "s1",
                                                now: Date(timeIntervalSince1970: 200))
        }
        XCTAssertNil(try checked().email)
        for field in ["iss", "sub", "nonce", "aud", "azp"] {
            let old = claims[field]
            claims[field] = "different"
            XCTAssertThrowsError(try checked())
            claims[field] = old
        }
        claims["aud"] = ["app", "other"]
        XCTAssertThrowsError(try checked())
        claims["azp"] = "app"
        XCTAssertEqual(try checked().subject, "s1")
        claims["exp"] = 200
        XCTAssertThrowsError(try checked())
    }

    func testScopeRotationAndCredentialBoundary() throws {
        let initial = try response(scopes).session(clientID: "app", identity: identity, previous: nil)
        let rotated = try response(nil, token: "next", refresh: "rotated", idToken: nil)
            .session(clientID: "app", identity: identity, previous: initial)
        XCTAssertEqual(rotated.refresh, "rotated")
        XCTAssertTrue(rotated.planEnabled)
        let reduced = try response("openid profile").session(clientID: "app", identity: identity, previous: rotated)
        XCTAssertFalse(reduced.planEnabled)
        XCTAssertThrowsError(try ChatGPTClient.request(.responses, session: reduced, body: Data()))
        XCTAssertThrowsError(try response(scopes).session(clientID: "other", identity: identity, previous: rotated))
        XCTAssertThrowsError(try response(scopes, token: "unsafe\r\n").session(clientID: "app", identity: identity, previous: nil))
        let inference = try ChatGPTClient.request(.responses, session: rotated, body: Data())
        XCTAssertEqual(inference.url?.absoluteString, "https://api.openai.com/v1/responses")
        XCTAssertEqual(inference.value(forHTTPHeaderField: "Authorization"), "Bearer next")
        let jwks = try ChatGPTClient.request(.keys, session: initial)
        XCTAssertNil(jwks.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(jwks.url?.host, "auth.openai.com")
        let payload = try JSONEncoder().encode(AppSettings())
        XCTAssertFalse(String(decoding: payload, as: UTF8.self).contains("refresh-fixture"))
    }

    func testAccountSpecificModelsAndPlanBody() throws {
        let data = Data(#"{"models":[{"slug":"b","visibility":"list","display_name":"Beta"},{"slug":"secret","visibility":"hide"},{"slug":"a","visibility":"list"},{"slug":"a","visibility":"list"}]}"#.utf8)
        let models = try ChatGPTClient.catalog(data)
        XCTAssertEqual(models.map(\.id), ["b","a"])
        XCTAssertEqual(models.first?.label, "Beta")
        let payload = try ChatGPTClient.payload(model: "b", instructions: "do", messages: [
            ChatMessage(role: .user, text: "one", imageDataBase64: "test"),
            ChatMessage(role: .assistant, text: "two")
        ], effort: .auto, toolbox: AssistantToolbox())
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        XCTAssertEqual(json["instructions"] as? String, "do")
        XCTAssertEqual(json["store"] as? Bool, false)
        XCTAssertEqual(json["stream"] as? Bool, true)
        XCTAssertNil(json["temperature"])
        XCTAssertNil(json["previous_response_id"])
        XCTAssertEqual((json["tools"] as? [[String: Any]])?.first?["type"] as? String, "namespace")
        XCTAssertEqual((json["input"] as? [[String: Any]])?.count, 2)
    }

    func testResponsesNeedsTerminalConfirmationAndHandlesLimit() throws {
        var stream = ChatGPTStream()
        try stream.push(#"data: {"type":"response.output_text.delta","delta":"incomplete script"}"#) { _ in }
        XCTAssertThrowsError(try stream.result())
        XCTAssertThrowsError(try stream.push(#"data: {"type":"response.incomplete"}"#) { _ in })
        XCTAssertThrowsError(try stream.push(#"data: {"type":"response.failed","response":{"error":{"code":"rate_limit_exceeded"}}}"#) { _ in }) {
            XCTAssertEqual($0 as? ChatGPTError, .rateLimit)
        }
        try stream.push(#"data: {"type":"response.completed","response":{"status":"completed","output":[{"type":"message","content":[{"type":"output_text","text":"OK"}]}],"usage":{"input_tokens":50,"output_tokens":12}}}"#) { _ in }
        XCTAssertEqual(try stream.result().content, "OK")
        XCTAssertEqual(try stream.result().usage?.totalTokens, 62)
    }

    func testResponsesUsesOnlyApprovedLocalTools() async throws {
        var stream = ChatGPTStream()
        try stream.push(#"data: {"type":"response.completed","response":{"status":"completed","output":[{"type":"function_call","call_id":"a","namespace":"scrita","name":"scrita_read","arguments":"{\"resource\":\"lock-screen\"}"}]}}"#) { _ in }
        let reply = try await OpenAICompatibleClient.resolveCalls(stream.result(), toolbox: AssistantToolbox(), onLog: nil,
                                                                   onStream: { _ in }) { exchange in
            let payload = try ChatGPTClient.payload(model: "m", instructions: "", messages: [],
                                                    effort: .auto, toolbox: nil, output: stream.output, exchange: exchange)
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? [String: Any])
            XCTAssertNil(body["tools"])
            let input = try XCTUnwrap(body["input"] as? [[String: Any]])
            XCTAssertEqual(input.last?["type"] as? String, "function_call_output")
            XCTAssertEqual(input.last?["call_id"] as? String, "a")
            return AIChatResult(content: "done")
        }
        XCTAssertEqual(reply.toolLabels, ["锁屏布局"])
    }

    #if canImport(CryptoKit)
    func testFreshPKCE() throws {
        let host = ChatGPTAuthorization.makeHostID()
        let a = try ChatGPTAuthorization(port: 10123, hostID: host, clientID: nil)
        let b = try ChatGPTAuthorization(port: 10124, hostID: host, clientID: nil)
        XCTAssertNotEqual(a.state, b.state)
        XCTAssertNotEqual(a.nonce, b.nonce)
        XCTAssertNotEqual(a.verifier, b.verifier)
        XCTAssertEqual(a.challenge, Data(SHA256.hash(data: Data(a.verifier.utf8))).base64URL)
    }
    #endif

    #if os(macOS)
    func testSignedIdentityFromIndependentLocalIssuerFixture() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["node", "-e", #"""
        const crypto = require('node:crypto');
        const {privateKey,publicKey} = crypto.generateKeyPairSync('rsa', {modulusLength:2048});
        const enc = obj => Buffer.from(JSON.stringify(obj)).toString('base64url');
        const claims = {sub:'one',aud:'myapp',nonce:'expected',iss:'https://auth.openai.com',iat:10,exp:200};
        const input = enc({alg:'RS256',kid:'test'})+'.'+enc(claims);
        const sig = crypto.sign('RSA-SHA256',Buffer.from(input),privateKey).toString('base64url');
        const key = {...publicKey.export({format:'jwk'}),kid:'test',alg:'RS256',use:'sig'};
        console.log(JSON.stringify({jwt:input+'.'+sig,jwks:JSON.stringify({keys:[key]})}));
        """#]
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let fixture = try JSONDecoder().decode([String: String].self, from: data)
        let token = try XCTUnwrap(fixture["jwt"])
        let keys = Data(try XCTUnwrap(fixture["jwks"]).utf8)
        func verify(_ jwt: String) throws -> ChatGPTIdentity {
            try ChatGPTIdentity.verify(jwt, jwks: keys, clientID: "myapp", nonce: "expected",
                                       expectedSubject: nil, now: Date(timeIntervalSince1970: 100))
        }
        XCTAssertEqual(try verify(token).subject, "one")
        var parts = token.components(separatedBy: ".")
        parts[2] = (parts[2].first == "A" ? "B" : "A") + parts[2].dropFirst()
        XCTAssertThrowsError(try verify(parts.joined(separator: ".")))
    }
    #endif
}
