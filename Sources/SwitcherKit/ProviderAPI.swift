import Foundation

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

public enum ProviderAPI {
    private static let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)

    static func request(for profile: Provider, key: String, testing: Bool) throws -> URLRequest {
        let validated = try profile.validated()
        guard let base = URL(string: validated.baseURL) else { throw SwitcherError("地址无效。") }
        var request = URLRequest(url: base.appendingPathComponent(testing ? "responses" : "models"), timeoutInterval: 25)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        if testing {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": validated.model, "input": "Reply with OK.", "max_output_tokens": 64,
                "stream": true, "store": false, "reasoning": ["effort": validated.effort]
            ])
        }
        return request
    }

    static func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw SwitcherError("无效的服务响应。") }
        switch http.statusCode {
        case 200...299: return
        case 300...399: throw SwitcherError("已阻止重定向，请填写最终服务地址。")
        case 401, 403: throw SwitcherError("密钥无效或无权访问该服务。")
        case 402: throw SwitcherError("账户余额不足。")
        case 404: throw SwitcherError("接口不存在，请检查 Base URL 和服务商协议。")
        case 429: throw SwitcherError("服务请求限额已到，请稍后重试。")
        default: throw SwitcherError("请求失败（HTTP \(http.statusCode)），请检查模型和服务地址。")
        }
    }

    static func modelIDs(_ data: Data) throws -> [String] {
        struct Models: Decodable {
            struct Model: Decodable { let id: String }
            let data: [Model]
        }
        guard let response = try? JSONDecoder().decode(Models.self, from: data) else {
            throw SwitcherError("无法识别模型列表，请手动填写模型 ID。")
        }
        let ids = Set(response.data.map(\.id).filter { !$0.isEmpty })
        guard !ids.isEmpty else { throw SwitcherError("未找到可用模型。") }
        return ids.sorted()
    }

    public static func models(for draft: Provider, key: String) async throws -> [String] {
        var profile = draft
        profile.model = "unused"
        let (data, response) = try await session.data(for: request(for: profile, key: key, testing: false))
        try validate(response)
        return try modelIDs(data)
    }

    static func isFinished(_ line: String) throws -> Bool {
        guard line.hasPrefix("data:"),
              let event = try? JSONSerialization.jsonObject(with: Data(line.dropFirst(5).utf8)) as? [String: Any],
              let type = event["type"] as? String else { return false }
        switch type {
        case "response.completed", "response.incomplete": return true
        case "error", "response.failed": throw SwitcherError("服务商未能完成 Responses 请求。")
        default: return false
        }
    }

    public static func test(_ profile: Provider, key: String) async throws {
        let (bytes, response) = try await session.bytes(for: request(for: profile.validated(), key: key, testing: true))
        try validate(response)
        for try await line in bytes.lines {
            if try isFinished(line) { return }
        }
        throw SwitcherError("未收到 Responses 流式结束事件，请确认服务商支持该协议。")
    }

    static func claudeRequest(for profile: Provider, key: String) throws -> URLRequest {
        let validated = try profile.validated()
        let endpoint = try validated.claudeEndpoint()
        guard let base = URL(string: endpoint) else { throw SwitcherError("Claude 服务地址无效。") }
        var request = URLRequest(url: base.appendingPathComponent("v1/messages"), timeoutInterval: 25)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": validated.model,
            "max_tokens": 32,
            "messages": [["role": "user", "content": "Reply with OK."]]
        ])
        return request
    }

    static func validateClaudeResponse(_ data: Data) throws {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SwitcherError("无法解析 Claude Anthropic 响应。")
        }
        if let type = json["type"] as? String, type == "error" {
            throw SwitcherError("服务商未能完成 Anthropic Messages 请求。")
        }
        guard json["content"] != nil || (json["type"] as? String) == "message" else {
            throw SwitcherError("未收到有效的 Anthropic Messages 响应。")
        }
    }

    public static func testClaude(_ profile: Provider, key: String) async throws {
        let (data, response) = try await session.data(for: claudeRequest(for: profile, key: key))
        try validate(response)
        try validateClaudeResponse(data)
    }
}