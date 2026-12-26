import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum OpenAIClientError: LocalizedError, Sendable {
    case invalidURL(String)
    case httpError(Int, String)
    case emptyResponse
    case decodingError(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let raw): return "无效接口地址：\(raw)"
        case .httpError(let code, let body): return "HTTP \(code)：\(body.prefix(160))"
        case .emptyResponse: return "接口返回为空"
        case .decodingError(let msg): return "解析失败：\(msg)"
        }
    }
}

public enum OpenAICompatibleClient {
    public static func normalizeBaseURL(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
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
        let candidate = base.hasSuffix("/v1") || base.contains("/v1/") ? "\(base)/models" : "\(base)/v1/models"
        guard let url = URL(string: candidate) else {
            throw OpenAIClientError.invalidURL(candidate)
        }
        return url
    }

    public static func chatCompletionsURL(baseURL: String) throws -> URL {
        let base = normalizeBaseURL(baseURL)
        let candidate = base.hasSuffix("/v1") || base.contains("/v1/") ? "\(base)/chat/completions" : "\(base)/v1/chat/completions"
        guard let url = URL(string: candidate) else {
            throw OpenAIClientError.invalidURL(candidate)
        }
        return url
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
        for msg in messages {
            if let b64 = msg.imageDataBase64, msg.role == .user, !b64.isEmpty {
                let parts: [[String: Any]] = [
                    ["type": "text", "text": msg.text],
                    ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(b64)"]]
                ]
                payloadMessages.append(["role": "user", "content": parts])
            } else {
                payloadMessages.append(["role": msg.role.rawValue, "content": msg.text])
            }
        }
        let body: [String: Any] = [
            "model": model,
            "messages": payloadMessages,
            "temperature": temperature,
            "stream": stream
        ]
        return try JSONSerialization.data(withJSONObject: body)
    }

    public static func fetchModels(baseURL: String, apiKey: String) async throws -> [AIModelItem] {
        let url = try modelsURL(baseURL: baseURL)
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "GET"
        if !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw OpenAIClientError.httpError(http.statusCode, text)
        }
        return try decodeModels(from: data)
    }

    public static func testConnection(baseURL: String, apiKey: String) async throws -> Int {
        let start = Date()
        _ = try await fetchModels(baseURL: baseURL, apiKey: apiKey)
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
        onDelta: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        let url = try chatCompletionsURL(baseURL: baseURL)
        var req = URLRequest(url: url, timeoutInterval: 90)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = try buildChatBody(
            model: model,
            systemPrompt: systemPrompt,
            messages: messages,
            temperature: temperature,
            stream: stream
        )

        #if canImport(Darwin)
        if stream {
            let (bytes, response) = try await URLSession.shared.bytes(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                var body = ""
                for try await line in bytes.lines { body += line; if body.count > 400 { break } }
                throw OpenAIClientError.httpError(http.statusCode, body)
            }
            var accumulated = ""
            for try await line in bytes.lines {
                guard let event = SSEParser.parseLine(line) else { continue }
                if let delta = event.deltaContent {
                    accumulated += delta
                    onDelta(accumulated)
                }
                if event.isDone { break }
            }
            guard !accumulated.isEmpty else { throw OpenAIClientError.emptyResponse }
            return accumulated
        }
        #endif

        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw OpenAIClientError.httpError(http.statusCode, text)
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw OpenAIClientError.emptyResponse
        }
        onDelta(content)
        return content
    }
}
