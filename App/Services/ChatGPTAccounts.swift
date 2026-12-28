import Foundation
import Observation
import ScritaCore
import Security

/// Independent of editable providers. The credential record is updated as
/// one Keychain item so a rotating refresh token cannot be partially saved.
private enum AccountVault {
    static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.liueggy.scrita.chatgpt",
         kSecAttrAccount as String: "local-profiles-v1"]
    }

    static func load() throws -> Data? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw ChatGPTError.storage }
        return data
    }

    static func save(_ data: Data) throws {
        let values = [kSecValueData as String: data] as [String: Any]
        let status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw ChatGPTError.storage }
        var q = query
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        q[kSecValueData as String] = data
        guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else { throw ChatGPTError.storage }
    }
}

@MainActor @Observable
final class ChatGPTAccounts {
    struct Account: Identifiable, Codable {
        let id: UUID
        fileprivate let clientID: String
        fileprivate var subject: String?
        fileprivate var session: ChatGPTSession?
        fileprivate var savedLabel: String?
        var models: [AIModelItem] = []
        var selectedModel: String?
        var connected: Bool { session != nil }
        var enabled: Bool { session?.planEnabled == true }
        var label: String { savedLabel ?? "待完成的登录" }
        var suffix: String { String(id.uuidString.suffix(5)) }
    }

    private struct Vault: Codable {
        var accounts: [Account] = []
        var selected: UUID?
        var welcomed = false
    }
    private var vault = Vault()
    private let client = ChatGPTClient()
    private var hostID: String
    private var canPersist = true
    @ObservationIgnored private var operation: Task<Void, Never>?
    @ObservationIgnored private var refreshes: [UUID: Task<ChatGPTSession, Error>] = [:]
    @ObservationIgnored private var requests: [UUID: Task<AIChatResult, Error>] = [:]
    private var signingOut: UUID?
    private(set) var busy = false
    private(set) var authorizing = false
    var notice: String?
    var welcome = false
    var limited = false

    init() {
        let key = "com.liueggy.scrita.host"
        if let id = UserDefaults.standard.string(forKey: key) { hostID = id }
        else {
            hostID = ChatGPTAuthorization.makeHostID()
            UserDefaults.standard.set(hostID, forKey: key)
        }
        do {
            if let data = try AccountVault.load() { vault = try JSONDecoder().decode(Vault.self, from: data) }
        } catch {
            canPersist = false
        }
    }

    var temporary: Bool { !canPersist }
    var accounts: [Account] { vault.accounts }
    var active: Account? { vault.accounts.first { $0.id == vault.selected } }
    var usingPlan: Bool { active?.enabled == true }
    var connectionLabel: String {
        if let active { return active.enabled ? "使用中" : "已登录" }
        return accounts.contains(where: \.connected) ? "已连接" : "登录"
    }

    var selection: (provider: AIProvider, model: AIModelItem)? {
        guard let profile = active, profile.enabled,
              let model = profile.models.first(where: { $0.id == profile.selectedModel }) else { return nil }
        let provider = AIProvider(id: profile.id, name: "ChatGPT", baseURL: ChatGPTAuthorization.resource,
                                  models: profile.models)
        return (provider, model)
    }

    private func save() {
        guard canPersist else { return }
        do { try AccountVault.save(JSONEncoder().encode(vault)) }
        catch {
            canPersist = false
            notice = "钥匙串不可写。新凭据仅在本次运行有效，退出登录时请在 ChatGPT 中确认撤销。"
        }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        notice = nil
        operation = Task { [weak self] in
            defer { self?.busy = false; self?.authorizing = false; self?.operation = nil }
            do { try await work() }
            catch is CancellationError { self?.notice = "已取消登录。" }
            catch let error as ChatGPTError {
                self?.notice = error.localizedDescription
                self?.limited = error == .rateLimit
            }
            catch { self?.notice = ChatGPTError.service.localizedDescription }
        }
    }

    func cancelLogin() {
        guard authorizing else { return }
        operation?.cancel()
    }

    func login(accountID: UUID? = nil) {
        run { [self] in
            let existing = accounts.first { $0.id == accountID }
            if accountID != nil && existing == nil { throw ChatGPTError.invalidIdentity }
            authorizing = true
            let (transaction, grant) = try await ChatGPTBrowser().authorize(hostID: hostID, clientID: existing?.clientID)
            try Task.checkCancellation()
            authorizing = false
            let id = existing?.id ?? UUID()
            if existing == nil {
                guard !accounts.contains(where: { $0.clientID == grant.clientID }) else { throw ChatGPTError.invalidIdentity }
                // Persist an issued registration before exchanging its one-use code.
                vault.accounts.append(Account(id: id, clientID: grant.clientID))
                save()
            }
            let session = try await client.login(transaction, grant: grant, expectedSubject: existing?.subject)
            try Task.checkCancellation()
            guard let index = accounts.firstIndex(where: { $0.id == id }) else { throw ChatGPTError.invalidIdentity }
            refreshes.removeValue(forKey: id)?.cancel()
            let identity = session.identity
            vault.accounts[index].session = session
            vault.accounts[index].subject = identity.subject
            vault.accounts[index].savedLabel = identity.email ?? identity.name ?? "ChatGPT"
            vault.accounts[index].models = []
            vault.selected = id
            limited = false
            save()
            guard session.planEnabled else {
                notice = "身份已验证。未获套餐授权，暂时不能用此账户生成。"
                return
            }
            try await loadModels(for: id)
        }
    }

    func choose(_ id: UUID) {
        guard !busy, let account = accounts.first(where: { $0.id == id }) else { return }
        if !account.connected { login(accountID: id); return }
        vault.selected = id
        limited = false
        save()
        if account.enabled { reload() }
    }

    func selectModel(_ slug: String) {
        guard let index = accounts.firstIndex(where: { $0.id == vault.selected }),
              accounts[index].models.contains(where: { $0.id == slug }) else { return }
        vault.accounts[index].selectedModel = slug
        save()
    }

    func useAPIKey() {
        vault.selected = nil
        limited = false
        save()
    }

    func reload() {
        guard let id = vault.selected else { return }
        run { [self] in try await loadModels(for: id) }
    }

    private func loadModels(for id: UUID) async throws {
        let models = try await client.models(for: fresh(id))
        guard let i = accounts.firstIndex(where: { $0.id == id }), accounts[i].connected else { throw ChatGPTError.expired }
        vault.accounts[i].models = models
        let previous = accounts[i].selectedModel
        if !models.contains(where: { $0.id == previous }) {
            vault.accounts[i].selectedModel = models.first?.id
        }
        if !vault.welcomed, vault.selected == id {
            vault.welcomed = true
            welcome = true
        }
        limited = false
        save()
    }

    private func fresh(_ id: UUID) async throws -> ChatGPTSession {
        guard signingOut != id, let current = accounts.first(where: { $0.id == id })?.session else {
            throw ChatGPTError.expired
        }
        guard current.planEnabled else { throw ChatGPTError.noPermission }
        guard current.needsRefresh else { return current }
        if let pending = refreshes[id] { return try await pending.value }
        let refresh = Task { @MainActor [self] in
            let replacement = try await client.renew(current)
            try Task.checkCancellation()
            guard signingOut != id, let i = accounts.firstIndex(where: { $0.id == id }),
                  accounts[i].connected else { throw ChatGPTError.expired }
            vault.accounts[i].session = replacement
            save()
            return replacement
        }
        refreshes[id] = refresh
        defer { refreshes.removeValue(forKey: id) }
        return try await refresh.value
    }

    func logout(_ id: UUID) {
        run { [self] in
            guard let index = accounts.firstIndex(where: { $0.id == id }),
                  let session = accounts[index].session else { return }
            signingOut = id
            defer { signingOut = nil }
            refreshes.removeValue(forKey: id)?.cancel()
            requests.removeValue(forKey: id)?.cancel()
            let revoked = await client.revoke(session)
            vault.accounts[index].session = nil
            vault.accounts[index].models = []
            vault.accounts[index].selectedModel = nil
            if vault.selected == id { vault.selected = nil }
            limited = false
            save()
            notice = revoked ? "已退出，可再次登录这个账户。" :
                "已在本机退出，远端撤销未确认。请在 ChatGPT 设置中检查连接。"
        }
    }

    func forget(_ id: UUID) {
        guard !busy, accounts.first(where: { $0.id == id })?.connected == false else { return }
        vault.accounts.removeAll { $0.id == id }
        if vault.selected == id { vault.selected = nil }
        save()
    }

    func send(id: UUID, model: String, instructions: String, messages: [ChatMessage], effort: ReasoningEffort,
              toolbox: AssistantToolbox?, onStream: @escaping @Sendable (AIChatStreamSnapshot) -> Void) async throws -> AIChatResult {
        guard vault.selected == id, selection?.model.id == model, requests[id] == nil else {
            throw ChatGPTError.noModels
        }
        let request = Task { @MainActor [self] in
            let session = try await fresh(id)
            try Task.checkCancellation()
            guard vault.selected == id, signingOut != id else { throw CancellationError() }
            return try await client.send(session: session, model: model, instructions: instructions, messages: messages,
                                         effort: effort, toolbox: toolbox, onStream: onStream)
        }
        requests[id] = request
        defer { requests.removeValue(forKey: id) }
        do {
            return try await withTaskCancellationHandler { try await request.value } onCancel: { request.cancel() }
        } catch let error as ChatGPTError {
            limited = error == .rateLimit
            throw error
        }
    }
}
