import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum OpenAIClientError: LocalizedError, Sendable {
    case invalidURL(String)
    case httpError(Int, String)
    case emptyResponse
    case decodingError(String)

    public var statusCode: Int? {
        if case .httpError(let code, _) = self { return code }
        return nil
    }

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let raw): return "无效接口地址：\(raw)"
        case .httpError(let code, let body): return "HTTP \(code)：\(body.prefix(240))"
        case .emptyResponse: return "接口返回为空"
        case .decodingError(let msg): return "解析失败：\(msg)"
        }
    }
}

public struct AIChatStreamSnapshot: Equatable, Sendable {
    public let reasoningText: String
    public let contentText: String
    public let reasoningSeconds: Int
    public var toolLabel: String?

    public init(reasoningText: String, contentText: String, reasoningSeconds: Int) {
        self.reasoningText = reasoningText
        self.contentText = contentText
        self.reasoningSeconds = reasoningSeconds
    }
}

public struct AIChatResult: Equatable, Sendable {
    public let content: String
    public let reasoningText: String?
    public let reasoningDurationSeconds: Int?
    public let usage: AIChatUsage?
    public internal(set) var toolLabels: [String] = []
    var calls: [AssistantFunctionCall] = []

    public init(content: String, reasoningText: String? = nil, reasoningDurationSeconds: Int? = nil, usage: AIChatUsage? = nil) {
        self.content = content
        self.reasoningText = reasoningText
        self.reasoningDurationSeconds = reasoningDurationSeconds
        self.usage = usage
    }
}

public struct StreamingContentSummary: Equatable, Sendable {
    public let proseText: String
    public let codeLineCount: Int?
    public let isCodeFenceClosed: Bool

    public init(proseText: String, codeLineCount: Int?, isCodeFenceClosed: Bool) {
        self.proseText = proseText
        self.codeLineCount = codeLineCount
        self.isCodeFenceClosed = isCodeFenceClosed
    }
}

public enum OpenAICompatibleClient {
    public static func normalizeBaseURL(_ raw: String) -> String {
        let zeroWidth = Set<UInt32>([0x200B, 0x200C, 0x200D, 0xFEFF])
        let cleaned = String(String.UnicodeScalarView(raw.unicodeScalars.filter {
            !CharacterSet.controlCharacters.contains($0) && !zeroWidth.contains($0.value)
        }))
        var trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard !trimmed.isEmpty else { return "" }
        if !trimmed.hasPrefix("http://") && !trimmed.hasPrefix("https://") {
            trimmed = "https://" + trimmed
        }
        if trimmed.hasSuffix("/chat/completions") {
            trimmed = String(trimmed.dropLast("/chat/completions".count))
        } else if trimmed.hasSuffix("/models") {
            trimmed = String(trimmed.dropLast("/models".count))
        }
        return trimmed
    }

    public static func modelsURL(baseURL: String) throws -> URL {
        let base = normalizeBaseURL(baseURL)
        guard !base.isEmpty else { throw OpenAIClientError.invalidURL(baseURL) }
        let candidate = base.hasSuffix("/v1") || base.contains("/v1/") ? "\(base)/models" : "\(base)/v1/models"
        guard let url = URL(string: candidate) else {
            throw OpenAIClientError.invalidURL(candidate)
        }
        return url
    }

    public static func chatCompletionsURL(baseURL: String) throws -> URL {
        let base = normalizeBaseURL(baseURL)
        guard !base.isEmpty else { throw OpenAIClientError.invalidURL(baseURL) }
        let candidate = base.hasSuffix("/v1") || base.contains("/v1/") ? "\(base)/chat/completions" : "\(base)/v1/chat/completions"
        guard let url = URL(string: candidate) else {
            throw OpenAIClientError.invalidURL(candidate)
        }
        return url
    }

    public static func extractAPIErrorMessage(from data: Data, fallbackText: String) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let err = json["error"] as? [String: Any], let msg = err["message"] as? String, !msg.isEmpty {
                return msg
            }
            if let err = json["error"] as? String, !err.isEmpty {
                return err
            }
            if let msg = json["message"] as? String, !msg.isEmpty {
                return msg
            }
        }
        let trimmed = fallbackText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "服务未返回错误详情" : String(trimmed.prefix(240))
    }

    /// Separates prose from fenced code blocks during streaming so chat bubbles never jump wildly with raw code.
    public static func summarizeStreamingContent(_ raw: String) -> StreamingContentSummary {
        AssistantReply(raw).stream
    }

    /// Relaxed decoder supporting `{ "data": [{ "id": ... }] }`, `{ "models": [...] }`, or plain arrays.
    public static func decodeModels(from data: Data) throws -> [AIModelItem] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) else {
            throw OpenAIClientError.decodingError("无法解析 JSON")
        }
        var rawItems: [Any] = []
        if let dict = obj as? [String: Any] {
            if let dataArr = dict["data"] as? [Any] {
                rawItems = dataArr
            } else if let modelsArr = dict["models"] as? [Any] {
                rawItems = modelsArr
            }
        } else if let arr = obj as? [Any] {
            rawItems = arr
        }

        var result: [AIModelItem] = []
        var seen = Set<String>()
        for entry in rawItems {
            let modelId: String?
            var explicitName: String?
            if let s = entry as? String {
                modelId = s
            } else if let dict = entry as? [String: Any] {
                modelId = (dict["id"] as? String) ?? (dict["name"] as? String)
                explicitName = dict["display_name"] as? String ?? dict["name"] as? String
            } else {
                modelId = nil
            }
            guard let id = modelId?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !id.isEmpty,
                  !seen.contains(id) else { continue }
            seen.insert(id)
            let label = (explicitName != nil && explicitName != id) ? explicitName : AIModelItem.formatDisplayName(for: id)
            result.append(AIModelItem(id: id, label: label, isVisible: true))
        }
        return result.sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }

    /// Sanitizes chat history, trims older turns for token savings, and injects provider-aware reasoning parameters.
    public static func buildChatBody(
        baseURL: String = "",
        model: String,
        systemPrompt: String,
        messages: [ChatMessage],
        temperature: Double,
        reasoningEffort: ReasoningEffort = .auto,
        stream: Bool,
        maxHistoryMessages: Int = 6
    ) throws -> Data {
        var payloadMessages: [[String: Any]] = [
            ["role": "system", "content": systemPrompt]
        ]

        let trimmedInput = maxHistoryMessages > 0 ? Array(messages.suffix(maxHistoryMessages)) : messages
        var normalizedRole: [String] = []
        var normalizedTexts: [String] = []
        var normalizedImages: [String?] = []

        for msg in trimmedInput {
            var trimmed = msg.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if msg.role == .assistant, let card = msg.card {
                if !trimmed.contains(card.title) { trimmed += "\n" + card.title }
                if !card.choices.isEmpty { trimmed += "\n选项：" + card.choices.joined(separator: " / ") }
                if let doc = card.document, msg.id == trimmedInput.dropLast().last?.id {
                    trimmed += "\nScrita API [\(doc.id)] \(doc.summary)\n\(doc.example)"
                }
            }
            if msg.role == .assistant {
                if trimmed.isEmpty ||
                    trimmed == "…" ||
                    trimmed.hasPrefix("请求失败") ||
                    trimmed.hasPrefix("已暂停生成") ||
                    trimmed.hasPrefix("尚未选择可用模型") ||
                    trimmed.hasPrefix("当前服务商") {
                    continue
                }
            } else if trimmed.isEmpty && (msg.imageDataBase64?.isEmpty ?? true) {
                continue
            }

            if let lastRole = normalizedRole.last, lastRole == msg.role.rawValue {
                let lastIdx = normalizedTexts.count - 1
                if !trimmed.isEmpty {
                    normalizedTexts[lastIdx] = normalizedTexts[lastIdx].isEmpty
                        ? trimmed
                        : normalizedTexts[lastIdx] + "\n\n" + trimmed
                }
                if let img = msg.imageDataBase64, !img.isEmpty {
                    normalizedImages[lastIdx] = img
                }
            } else {
                normalizedRole.append(msg.role.rawValue)
                normalizedTexts.append(trimmed)
                normalizedImages.append(msg.imageDataBase64)
            }
        }

        let lastUserIdx = normalizedRole.lastIndex(of: ChatRole.user.rawValue)
        for i in 0..<normalizedRole.count {
            let role = normalizedRole[i]
            let text = normalizedTexts[i]
            if i == lastUserIdx, let b64 = normalizedImages[i], role == ChatRole.user.rawValue, !b64.isEmpty {
                let parts: [[String: Any]] = [
                    ["type": "text", "text": text],
                    ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(b64)"]]
                ]
                payloadMessages.append(["role": role, "content": parts])
            } else {
                payloadMessages.append(["role": role, "content": text])
            }
        }

        var body: [String: Any] = [
            "model": model,
            "messages": payloadMessages,
            "stream": stream
        ]

        let hostLower = baseURL.lowercased()
        let modelLower = model.lowercased()
        let isDeepSeekAPI = hostLower.contains("deepseek.com")
        let isDeepSeekModel = modelLower.contains("deepseek")
        let isOpenRouter = hostLower.contains("openrouter.ai")
        let isPureReasoner = modelLower.contains("reasoner") ||
            modelLower.hasPrefix("o1") || modelLower.hasPrefix("o3") || modelLower.hasPrefix("o4") ||
            modelLower.contains("/o1") || modelLower.contains("/o3") || modelLower.contains("/o4") ||
            modelLower.contains("qwq")

        switch reasoningEffort {
        case .auto:
            break
        case .none:
            if isOpenRouter {
                body["reasoning"] = ["enabled": false]
            } else if (isDeepSeekAPI || isDeepSeekModel) && !modelLower.contains("reasoner") {
                body["thinking"] = ["type": "disabled"]
                if isDeepSeekAPI {
                    body["reasoning_effort"] = "none"
                }
            } else if !isPureReasoner {
                body["reasoning_effort"] = "none"
            }
        case .low, .medium, .high, .max:
            if isDeepSeekAPI {
                body["thinking"] = ["type": "enabled"]
                body["reasoning_effort"] = reasoningEffort.rawValue
            } else if isOpenRouter {
                body["reasoning_effort"] = reasoningEffort.rawValue
            } else {
                body["reasoning_effort"] = (reasoningEffort == .max) ? "high" : reasoningEffort.rawValue
                if isDeepSeekModel && !modelLower.contains("reasoner") {
                    body["thinking"] = ["type": "enabled"]
                }
            }
        }

        let isThinkingEnabled = reasoningEffort != .auto && reasoningEffort != .none
        let omitTemperature = isPureReasoner ||
            ((isDeepSeekAPI || isDeepSeekModel) && isThinkingEnabled) ||
            ((modelLower.contains("gpt-5") || modelLower.contains("gpt-6")) && isThinkingEnabled)
        if !omitTemperature {
            body["temperature"] = temperature
        }

        return try JSONSerialization.data(withJSONObject: body)
    }

    private static func makeEphemeralSession(requestTimeout: TimeInterval = 180) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = max(requestTimeout + 60, 300)
        config.httpShouldUsePipelining = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }

    private static func isTransientNetworkError(_ error: Error) -> Bool {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .networkConnectionLost, .timedOut, .cannotConnectToHost:
                return true
            default:
                return false
            }
        }
        return false
    }

    public static func fetchModels(
        baseURL: String,
        apiKey: String,
        onLog: (@Sendable (AppLogLevel, String, String?) -> Void)? = nil
    ) async throws -> [AIModelItem] {
        let url = try modelsURL(baseURL: baseURL)
        let cleanKey = AIKeySanitizer.cleanKey(apiKey)
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.httpMethod = "GET"
        req.setValue(ScritaBuild.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        if !cleanKey.isEmpty {
            req.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
        }

        let start = Date()
        onLog?(.network, "GET \(url.absoluteString)", "key=\(AIKeySanitizer.maskKey(cleanKey))")

        let session = makeEphemeralSession(requestTimeout: 25)
        defer { session.finishTasksAndInvalidate() }

        do {
            let (data, response) = try await session.data(for: req)
            let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let raw = String(data: data, encoding: .utf8) ?? ""
                let msg = extractAPIErrorMessage(from: data, fallbackText: raw)
                onLog?(.error, "GET /models HTTP \(http.statusCode) (\(ms)ms)", msg)
                throw OpenAIClientError.httpError(http.statusCode, msg)
            }
            let models = try decodeModels(from: data)
            onLog?(.network, "GET /models 成功 · \(models.count) 个 (\(ms)ms)", url.host)
            return models
        } catch {
            if !(error is OpenAIClientError) {
                let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
                onLog?(.error, "GET /models 失败 (\(ms)ms)", error.localizedDescription)
            }
            throw error
        }
    }

    public static func testConnection(
        baseURL: String,
        apiKey: String,
        onLog: (@Sendable (AppLogLevel, String, String?) -> Void)? = nil
    ) async throws -> Int {
        let start = Date()
        _ = try await fetchModels(baseURL: baseURL, apiKey: apiKey, onLog: onLog)
        return max(1, Int(Date().timeIntervalSince(start) * 1000))
    }

    public static func sendChat(
        baseURL: String,
        apiKey: String,
        model: String,
        systemPrompt: String,
        messages: [ChatMessage],
        temperature: Double,
        reasoningEffort: ReasoningEffort = .auto,
        stream: Bool,
        onLog: (@Sendable (AppLogLevel, String, String?) -> Void)? = nil,
        onDelta: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        let res = try await sendChatResult(
            baseURL: baseURL,
            apiKey: apiKey,
            model: model,
            systemPrompt: systemPrompt,
            messages: messages,
            temperature: temperature,
            reasoningEffort: reasoningEffort,
            stream: stream,
            onLog: onLog,
            onStream: { snap in
                if !snap.contentText.isEmpty {
                    onDelta(snap.contentText)
                }
            }
        )
        return res.content
    }

    public static func sendChatResult(
        baseURL: String,
        apiKey: String,
        model: String,
        systemPrompt: String,
        messages: [ChatMessage],
        temperature: Double,
        reasoningEffort: ReasoningEffort = .auto,
        stream: Bool,
        maxHistoryMessages: Int = 6,
        toolbox: AssistantToolbox? = nil,
        onLog: (@Sendable (AppLogLevel, String, String?) -> Void)? = nil,
        onStream: @escaping @Sendable (AIChatStreamSnapshot) -> Void
    ) async throws -> AIChatResult {
        func request(_ round: AssistantToolRound) async throws -> AIChatResult {
            try Task.checkCancellation()
            return try await sendRound(
                baseURL: baseURL, apiKey: apiKey, model: model, systemPrompt: systemPrompt,
                messages: messages, temperature: temperature, reasoningEffort: reasoningEffort,
                stream: stream, maxHistoryMessages: maxHistoryMessages, round: round,
                onLog: onLog, onStream: onStream
            )
        }
        let first = try await request(toolbox.map(AssistantToolRound.offer) ?? .disabled)
        return try await resolveCalls(first, toolbox: toolbox, onLog: onLog, onStream: onStream) { exchange in
            try await request(.finish(exchange))
        }
    }

    static func resolveCalls(
        _ first: AIChatResult, toolbox: AssistantToolbox?,
        onLog: (@Sendable (AppLogLevel, String, String?) -> Void)?,
        onStream: @escaping @Sendable (AIChatStreamSnapshot) -> Void,
        finish: (AssistantToolExchange) async throws -> AIChatResult
    ) async throws -> AIChatResult {
        guard !first.calls.isEmpty else { return first }
        try Task.checkCancellation()
        guard let toolbox else { throw OpenAIClientError.decodingError("本次会话未开启函数调用。") }
        switch try toolbox.resolve(first) {
        case .present(let card):
            let encoded = String(decoding: try JSONEncoder().encode(card), as: UTF8.self)
            let prose = AssistantReply(first.content).stream.proseText
            var reply = AIChatResult(content: prose + "\n```scrita-ui\n" + encoded + "\n```",
                                     reasoningText: first.reasoningText, reasoningDurationSeconds: first.reasoningDurationSeconds,
                                     usage: first.usage)
            reply.toolLabels = ["交互选项"]
            return reply
        case .read(let exchange):
            let labels = exchange.responses.map(\.label)
            var activity = AIChatStreamSnapshot(reasoningText: "", contentText: "", reasoningSeconds: 0)
            activity.toolLabel = "查阅 " + labels.joined(separator: "、")
            onStream(activity)
            onLog?(.info, "已读取本地资料", labels.joined(separator: "、"))
            let second = try await finish(exchange)
            guard second.calls.isEmpty else {
                throw OpenAIClientError.decodingError("已完成一轮工具读取，不再继续调用。")
            }
            var usage: AIChatUsage?
            if let a = first.usage, let b = second.usage {
                usage = AIChatUsage(promptTokens: a.promptTokens + b.promptTokens,
                                    completionTokens: a.completionTokens + b.completionTokens)
            }
            var reply = AIChatResult(content: second.content, reasoningText: second.reasoningText,
                                     reasoningDurationSeconds: second.reasoningDurationSeconds, usage: usage)
            reply.toolLabels = labels
            return reply
        }
    }

    private static func sendRound(
        baseURL: String,
        apiKey: String,
        model: String,
        systemPrompt: String,
        messages: [ChatMessage],
        temperature: Double,
        reasoningEffort: ReasoningEffort = .auto,
        stream: Bool,
        maxHistoryMessages: Int = 6,
        round: AssistantToolRound,
        onLog: (@Sendable (AppLogLevel, String, String?) -> Void)? = nil,
        onStream: @escaping @Sendable (AIChatStreamSnapshot) -> Void
    ) async throws -> AIChatResult {
        let url = try chatCompletionsURL(baseURL: baseURL)
        let cleanKey = AIKeySanitizer.cleanKey(apiKey)
        let start = Date()
        onLog?(
            .network,
            "POST \(url.absoluteString) · \(model)",
            "stream=\(stream) · effort=\(reasoningEffort.rawValue) · msgs=\(messages.count) · maxHist=\(maxHistoryMessages) · key=\(AIKeySanitizer.maskKey(cleanKey))"
        )

        do {
            let result = try await performSingleChatResult(
                baseURL: baseURL,
                url: url,
                cleanKey: cleanKey,
                model: model,
                systemPrompt: systemPrompt,
                messages: messages,
                temperature: temperature,
                reasoningEffort: reasoningEffort,
                stream: stream,
                maxHistoryMessages: maxHistoryMessages,
                round: round,
                forceCloseConnection: false,
                onLog: onLog,
                onStream: onStream
            )
            let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
            let usageDesc = result.usage.map { " · tok=\($0.promptTokens)/\($0.completionTokens)" } ?? ""
            onLog?(
                .network,
                "POST /chat/completions HTTP 200 (\(ms)ms)",
                "model=\(model) · chars=\(result.content.count) · reasoning=\(result.reasoningText?.count ?? 0)\(usageDesc)"
            )
            return result
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled || Task.isCancelled {
                onLog?(.info, "已手动暂停 AI 生成", "model=\(model)")
                throw CancellationError()
            }

            // Older gateways reject optional parameters. Retry the initial turn
            // without tool definitions; keep the response chain on a follow-up.
            if reasoningEffort != .auto || round.offersTools,
               let clientErr = error as? OpenAIClientError,
               case .httpError(let code, let msg) = clientErr,
               (code == 400 || code == 422) {
                onLog?(.warning, "模型不支持可选参数，改用兼容模式", String(msg.prefix(200)))
                let compatResult = try await performSingleChatResult(
                    baseURL: baseURL,
                    url: url,
                    cleanKey: cleanKey,
                    model: model,
                    systemPrompt: systemPrompt,
                    messages: messages,
                    temperature: temperature,
                    reasoningEffort: .auto,
                    stream: stream,
                    maxHistoryMessages: maxHistoryMessages,
                    round: round.offersTools ? .disabled : round,
                    forceCloseConnection: false,
                    onLog: onLog,
                    onStream: onStream
                )
                let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
                onLog?(.network, "兼容回退成功 HTTP 200 (\(ms)ms)", "model=\(model) · chars=\(compatResult.content.count)")
                return compatResult
            }

            let shouldFallback: Bool
            if stream, let clientErr = error as? OpenAIClientError, case .emptyResponse = clientErr {
                shouldFallback = true
            } else if isTransientNetworkError(error) {
                shouldFallback = true
            } else {
                shouldFallback = false
            }

            if shouldFallback {
                let nsErr = error as NSError
                onLog?(.warning, "流式连接中断，正在使用独立连接回退重试…", "[\(nsErr.domain) \(nsErr.code)] \(error.localizedDescription)")
                let retryResult = try await performSingleChatResult(
                    baseURL: baseURL,
                    url: url,
                    cleanKey: cleanKey,
                    model: model,
                    systemPrompt: systemPrompt,
                    messages: messages,
                    temperature: temperature,
                    reasoningEffort: reasoningEffort,
                    stream: false,
                    maxHistoryMessages: maxHistoryMessages,
                    round: round,
                    forceCloseConnection: true,
                    onLog: onLog,
                    onStream: onStream
                )
                let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
                onLog?(.network, "回退非流式成功 HTTP 200 (\(ms)ms)", "model=\(model) · chars=\(retryResult.content.count)")
                return retryResult
            }

            let nsErr = error as NSError
            let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
            onLog?(.error, "POST /chat/completions 失败 (\(ms)ms)", "[\(nsErr.domain) \(nsErr.code)] \(error.localizedDescription)")
            throw error
        }
    }

    private static func performSingleChatResult(
        baseURL: String,
        url: URL,
        cleanKey: String,
        model: String,
        systemPrompt: String,
        messages: [ChatMessage],
        temperature: Double,
        reasoningEffort: ReasoningEffort,
        stream: Bool,
        maxHistoryMessages: Int,
        round: AssistantToolRound,
        forceCloseConnection: Bool,
        onLog: (@Sendable (AppLogLevel, String, String?) -> Void)?,
        onStream: @escaping @Sendable (AIChatStreamSnapshot) -> Void
    ) async throws -> AIChatResult {
        var req = URLRequest(url: url, timeoutInterval: 180)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(stream ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        req.setValue(ScritaBuild.userAgent, forHTTPHeaderField: "User-Agent")
        if forceCloseConnection {
            req.setValue("close", forHTTPHeaderField: "Connection")
        }
        if !cleanKey.isEmpty {
            req.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
        }
        let payload = try buildChatBody(
            baseURL: baseURL,
            model: model,
            systemPrompt: systemPrompt,
            messages: messages,
            temperature: temperature,
            reasoningEffort: reasoningEffort,
            stream: stream,
            maxHistoryMessages: maxHistoryMessages
        )

        req.httpBody = try round.prepare(payload)
        let session = makeEphemeralSession(requestTimeout: 180)
        defer { session.finishTasksAndInvalidate() }

        #if canImport(Darwin)
        if stream {
            let (bytes, response) = try await session.bytes(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                var body = ""
                for try await line in bytes.lines {
                    body += line
                    if body.count > 1200 { break }
                }
                let rawData = body.data(using: .utf8) ?? Data()
                let msg = extractAPIErrorMessage(from: rawData, fallbackText: body)
                throw OpenAIClientError.httpError(http.statusCode, msg)
            }

            if response.mimeType?.lowercased() == "application/json" {
                // Some otherwise compatible gateways ignore stream=true. Decode
                // their completed response without sending a second paid request.
                var data = Data()
                for try await byte in bytes { data.append(byte) }
                try Task.checkCancellation()
                return try decodeChatResult(data, onStream: onStream)
            }
            var accumulator = ChatStreamAccumulator()
            for try await line in bytes.lines {
                try Task.checkCancellation()
                try accumulator.push(line, onStream: onStream)
                if accumulator.sawDone { break }
            }
            return try accumulator.finish(onStream: onStream)
        }
        #endif

        let (data, response) = try await session.data(for: req)
        try Task.checkCancellation()
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let text = String(data: data, encoding: .utf8) ?? ""
            let msg = extractAPIErrorMessage(from: data, fallbackText: text)
            throw OpenAIClientError.httpError(http.statusCode, msg)
        }
        if response.mimeType?.lowercased() == "text/event-stream" {
            var accumulator = ChatStreamAccumulator()
            for line in String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline) {
                try Task.checkCancellation()
                try accumulator.push(String(line), onStream: onStream)
                if accumulator.sawDone { break }
            }
            return try accumulator.finish(onStream: onStream)
        }
        return try decodeChatResult(data, onStream: onStream)
    }

    static func decodeChatResult(_ data: Data, onStream: (AIChatStreamSnapshot) -> Void) throws -> AIChatResult {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any] else {
            throw OpenAIClientError.emptyResponse
        }
        var parsedUsage: AIChatUsage?
        if let usageDict = json["usage"] as? [String: Any],
           let pt = usageDict["prompt_tokens"] as? Int,
           let ct = usageDict["completion_tokens"] as? Int {
            parsedUsage = AIChatUsage(promptTokens: pt, completionTokens: ct)
        }
        let rawContent = message["content"] as? String ?? ""
        let rawReasoning = (message["reasoning_content"] as? String) ?? (message["reasoning"] as? String) ?? ""
        var tools = AssistantFunctionCall.Collector()
        try tools.append(AssistantFunctionCall.Fragment.decode(message["tool_calls"]))
        onStream(AIChatStreamSnapshot(reasoningText: rawReasoning, contentText: rawContent, reasoningSeconds: 0))
        return try validatedReply(
            content: rawContent, reasoning: rawReasoning, seconds: nil, usage: parsedUsage,
            calls: tools.calls, finishReason: choices.first?["finish_reason"] as? String, completed: true
        )
    }

    /// Neither private reasoning nor a cut-off response is executable script.
    static func validatedReply(content: String, reasoning: String, seconds: Int?, usage: AIChatUsage?,
                               calls: [AssistantFunctionCall], finishReason: String?, completed: Bool) throws -> AIChatResult {
        guard completed, finishReason != "length", finishReason != "content_filter" else {
            throw OpenAIClientError.decodingError("模型输出被截断，已保留原代码。")
        }
        if finishReason == "tool_calls" && calls.isEmpty {
            throw OpenAIClientError.decodingError("工具调用缺少参数。")
        }
        if calls.isEmpty && content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if !reasoning.isEmpty { throw OpenAIClientError.decodingError("模型仅返回思考过程，没有最终答复。") }
            throw OpenAIClientError.emptyResponse
        }
        var result = AIChatResult(content: content, reasoningText: reasoning.isEmpty ? nil : reasoning,
                                  reasoningDurationSeconds: seconds, usage: usage)
        result.calls = calls
        return result
    }
}
