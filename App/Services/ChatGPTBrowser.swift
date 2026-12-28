import AuthenticationServices
import Foundation
import Network
import ScritaCore
import UIKit

/// A short-lived listener for the OSS redirect. Only the system authentication
/// session sees the user's password. It is unrelated to script web views.
@MainActor
final class ChatGPTBrowser: NSObject, ASWebAuthenticationPresentationContextProviding {
    typealias ResultPair = (ChatGPTAuthorization, ChatGPTAuthorization.Grant)
    private var pending: CheckedContinuation<ResultPair, Error>?
    private var listener: NWListener?
    private var browser: ASWebAuthenticationSession?
    private var timeout: Task<Void, Never>?
    private var clients: [UUID: NWConnection] = [:]
    private var attempt: ChatGPTAuthorization?
    private var anchor: UIWindow?
    private var received = false

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        anchor ?? ASPresentationAnchor()
    }

    func authorize(hostID: String, clientID: String?) async throws -> ResultPair {
        guard pending == nil else { throw ChatGPTError.browser }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive && $0.keyWindow != nil }
        guard let window = scene?.keyWindow else { throw ChatGPTError.browser }
        anchor = window
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        parameters.requiredInterfaceType = .loopback
        let server = try NWListener(using: parameters)
        listener = server
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending = continuation
                server.stateUpdateHandler = { [weak self] state in
                    Task { @MainActor in
                        guard let self, self.pending != nil else { return }
                        switch state {
                        case .ready:
                            self.open(hostID: hostID, clientID: clientID)
                        case .failed: self.finish(.failure(ChatGPTError.browser))
                        default: break
                        }
                    }
                }
                server.newConnectionHandler = { [weak self] peer in
                    Task { @MainActor in
                        guard let self else { peer.cancel(); return }
                        self.accept(peer)
                    }
                }
                server.start(queue: .main)
                timeout = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(300))
                    if !Task.isCancelled { self?.finish(.failure(ChatGPTError.browser)) }
                }
                if Task.isCancelled { cancel() }
            }
        } onCancel: { [weak self] in
            Task { @MainActor in self?.cancel() }
        }
    }

    func cancel() { finish(.failure(CancellationError())) }

    private func open(hostID: String, clientID: String?) {
        guard browser == nil else { return }
        do {
            guard let port = listener?.port?.rawValue else { throw ChatGPTError.browser }
            let transaction = try ChatGPTAuthorization(port: port, hostID: hostID, clientID: clientID)
            attempt = transaction
            // The OSS callback is HTTP loopback, not an app-specific URI. End
            // the session after the listener has verified that exact callback.
            let auth = ASWebAuthenticationSession(url: try transaction.browserURL(),
                                                  callbackURLScheme: nil) { [weak self] _, error in
                Task { @MainActor in
                    guard let self, self.pending != nil, !self.received else { return }
                    if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
                        self.cancel()
                    } else { self.finish(.failure(ChatGPTError.browser)) }
                }
            }
            auth.presentationContextProvider = self
            browser = auth
            guard auth.start() else { throw ChatGPTError.browser }
        } catch { finish(.failure(ChatGPTError.browser)) }
    }

    private func accept(_ peer: NWConnection) {
        guard !received, pending != nil, clients.count < 8,
              case .hostPort(let host, _) = peer.endpoint,
              case .ipv4(let ip) = host, ip.rawValue == Data([127, 0, 0, 1]) else {
            peer.cancel()
            return
        }
        let id = UUID()
        clients[id] = peer
        peer.start(queue: .main)
        read(id, buffer: Data())
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(8))
            self?.clients.removeValue(forKey: id)?.cancel()
        }
    }

    private func read(_ id: UUID, buffer: Data) {
        guard let peer = clients[id] else { return }
        peer.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, complete, error in
            Task { @MainActor in
                guard let self, let connection = self.clients[id] else { return }
                var bytes = buffer
                if let data { bytes.append(data) }
                guard error == nil, bytes.count <= 16_384, !self.received, let attempt = self.attempt else {
                    self.clients.removeValue(forKey: id)?.cancel()
                    return
                }
                if !complete && bytes.range(of: Data("\r\n\r\n".utf8)) == nil {
                    self.read(id, buffer: bytes)
                    return
                }
                let result: Result<ResultPair, Error>?
                do {
                    result = .success((attempt, try attempt.callback(request: bytes)))
                } catch ChatGPTError.denied {
                    result = .failure(ChatGPTError.denied)
                } catch {
                    // An unrelated request must not abort a valid pending flow.
                    result = nil
                }
                self.received = result != nil
                let status = result == nil ? "400 Bad Request" : "200 OK"
                let message = result == nil ? "Invalid request." : "Return to Scrita to finish."
                let headers = [
                    "HTTP/1.1 " + status, "Content-Type: text/plain; charset=utf-8",
                    "Content-Length: \(message.utf8.count)", "Cache-Control: no-store",
                    "Content-Security-Policy: default-src 'none'", "Referrer-Policy: no-referrer",
                    "Connection: close", "", message
                ].joined(separator: "\r\n")
                connection.send(content: Data(headers.utf8), completion: .contentProcessed { [weak self] _ in
                    Task { @MainActor in
                        self?.clients.removeValue(forKey: id)?.cancel()
                        if let result { self?.finish(result) }
                    }
                })
            }
        }
    }

    private func finish(_ result: Result<ResultPair, Error>) {
        guard let pending else { return }
        self.pending = nil
        timeout?.cancel()
        timeout = nil
        browser?.cancel()
        browser = nil
        listener?.cancel()
        listener = nil
        attempt = nil
        anchor = nil
        for connection in clients.values { connection.cancel() }
        clients.removeAll()
        pending.resume(with: result)
    }
}
