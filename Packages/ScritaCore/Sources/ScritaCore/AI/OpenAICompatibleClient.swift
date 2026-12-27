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

    /// Sanitizes chat history: drops placeholder/error assistant bubbles and merges consecutive same-role messages
    /// so strict OpenAI-compatible gateways (e.g. DeepSeek reasoner) always receive alternating user/assistant turns.
    public static func buildChatBody(
        model: String,
        systemPrompt: String,
        messages: [ChatMessage],
        temperature: Double,
        stream: Bool
    ) throws -> Data {
        var payloadMessages: [[String: Any]] = [
            ["role": "system", "content": systemPrompt]
        ]

        var normalizedRole: [String] = []
        var normalizedTexts: [String] = []
        var normalizedImages: [String?] = []

        for msg in messages {
            let trimmed = msg.text.trimmingCharacters(in: .whitespacesAndNewlines)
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

        for i in 0..<normalizedRole.count {
            let role = normalizedRole[i]
            let text = normalizedTexts[i]
            if let b64 = normalizedImages[i], role == ChatRole.user.rawValue, !b64.isEmpty {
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
        if !model.lowercased().contains("reasoner") {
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
        req.setValue("Scrita/1.1", forHTTPHeaderField: "User-Agent")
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
        stream: Bool,
        onLog: (@Sendable (AppLogLevel, String, String?) -> Void)? = nil,
        onDelta: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        let url = try chatCompletionsURL(baseURL: baseURL)
        let cleanKey = AIKeySanitizer.cleanKey(apiKey)
        let start = Date()
        onLog?(.network, "POST \(url.absoluteString) · \(model)", "stream=\(stream) · msgs=\(messages.count) · key=\(AIKeySanitizer.maskKey(cleanKey))")

        do {
            let result = try await performSingleChat(
                url: url,
                cleanKey: cleanKey,
                model: model,
                systemPrompt: systemPrompt,
                messages: messages,
                temperature: temperature,
                stream: stream,
                forceCloseConnection: false,
                onLog: onLog,
                onDelta: onDelta
            )
            let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
            onLog?(.network, "POST /chat/completions HTTP 200 (\(ms)ms)", "model=\(model) · chars=\(result.count)")
            return result
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled || Task.isCancelled {
                onLog?(.info, "已手动暂停 AI 生成", "model=\(model)")
                throw CancellationError()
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
                let retryResult = try await performSingleChat(
                    url: url,
                    cleanKey: cleanKey,
                    model: model,
                    systemPrompt: systemPrompt,
                    messages: messages,
                    temperature: temperature,
                    stream: false,
                    forceCloseConnection: true,
                    onLog: onLog,
                    onDelta: onDelta
                )
                let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
                onLog?(.network, "回退非流式成功 HTTP 200 (\(ms)ms)", "model=\(model) · chars=\(retryResult.count)")
                return retryResult
            }

            let nsErr = error as NSError
            let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
            onLog?(.error, "POST /chat/completions 失败 (\(ms)ms)", "[\(nsErr.domain) \(nsErr.code)] \(error.localizedDescription)")
            throw error
        }
    }

    private static func performSingleChat(
        url: URL,
        cleanKey: String,
        model: String,
        systemPrompt: String,
        messages: [ChatMessage],
        temperature: Double,
        stream: Bool,
        forceCloseConnection: Bool,
        onLog: (@Sendable (AppLogLevel, String, String?) -> Void)?,
        onDelta: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        var req = URLRequest(url: url, timeoutInterval: 180)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(stream ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        req.setValue("Scrita/1.1", forHTTPHeaderField: "User-Agent")
        if forceCloseConnection {
            req.setValue("close", forHTTPHeaderField: "Connection")
        }
        if !cleanKey.isEmpty {
            req.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = try buildChatBody(
            model: model,
            systemPrompt: systemPrompt,
            messages: messages,
            temperature: temperature,
            stream: stream
        )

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
            var accumulatedContent = ""
            var accumulatedReasoning = ""
            for try await line in bytes.lines {
                try Task.checkCancellation()
                guard let event = SSEParser.parseLine(line) else { continue }
                if let errMsg = event.errorMessage {
                    throw OpenAIClientError.httpError(200, errMsg)
                }
                if let reasoning = event.reasoningDelta {
                    accumulatedReasoning += reasoning
                    if accumulatedContent.isEmpty {
                        onDelta("思考中…\n" + String(accumulatedReasoning.suffix(240)))
                    }
                }
                if let delta = event.deltaContent {
                    accumulatedContent += delta
                    onDelta(accumulatedContent)
                }
                if event.isDone { break }
            }
            if accumulatedContent.isEmpty && !accumulatedReasoning.isEmpty {
                onLog?(.warning, "模型仅返回 reasoning 内容", "model=\(model)")
                return accumulatedReasoning
            }
            guard !accumulatedContent.isEmpty else { throw OpenAIClientError.emptyResponse }
            return accumulatedContent
        }
        #endif

        let (data, response) = try await session.data(for: req)
        try Task.checkCancellation()
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let text = String(data: data, encoding: .utf8) ?? ""
            let msg = extractAPIErrorMessage(from: data, fallbackText: text)
            throw OpenAIClientError.httpError(http.statusCode, msg)
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any] else {
            throw OpenAIClientError.emptyResponse
        }
        let content = (message["content"] as? String) ?? (message["reasoning_content"] as? String) ?? ""
        guard !content.isEmpty else { throw OpenAIClientError.emptyResponse }
        onDelta(content)
        return content
    }
}
