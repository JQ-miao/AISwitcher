import Foundation
import TOMLKit

public struct SwitcherError: LocalizedError, Sendable {
    public let errorDescription: String?
    public init(_ message: String) { errorDescription = message }
}

public struct EndpointOption: Equatable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let baseURL: String
    public let defaultModel: String

    public init(id: String, label: String, baseURL: String, defaultModel: String) {
        self.id = id
        self.label = label
        self.baseURL = baseURL
        self.defaultModel = defaultModel
    }
}

public struct ClaudeRoleModels: Equatable, Sendable {
    public let primary: String
    public let opus: String
    public let sonnet: String
    public let haiku: String
    public let subagent: String

    public init(primary: String, opus: String, sonnet: String, haiku: String, subagent: String) {
        self.primary = primary
        self.opus = opus
        self.sonnet = sonnet
        self.haiku = haiku
        self.subagent = subagent
    }
}

public enum ProviderPreset: String, CaseIterable, Identifiable, Sendable {
    case deepseek
    case kimi
    case qwen
    case zhipu
    case volcengine

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .deepseek: return "DeepSeek"
        case .kimi: return "Kimi"
        case .qwen: return "通义千问"
        case .zhipu: return "智谱 GLM"
        case .volcengine: return "火山方舟"
        }
    }

    public var menuSubtitle: String {
        switch self {
        case .deepseek: return "DeepSeek"
        case .kimi: return "Kimi · 月之暗面"
        case .qwen: return "通义千问 · 阿里云百炼"
        case .zhipu: return "智谱 GLM · BigModel"
        case .volcengine: return "火山方舟 · 豆包"
        }
    }

    public var defaultBaseURL: String {
        switch self {
        case .deepseek: return "https://api.deepseek.com"
        case .kimi: return "https://api.moonshot.cn/v1"
        case .qwen: return "https://dashscope.aliyuncs.com/compatible-mode/v1"
        case .zhipu: return "https://open.bigmodel.cn/api/v1"
        case .volcengine: return "https://ark.cn-beijing.volces.com/api/v3"
        }
    }

    public var defaultModel: String {
        switch self {
        case .deepseek: return "deepseek-flash"
        case .kimi: return "kimi-k3.1-pro"
        case .qwen: return "qwen3.7-plus"
        case .zhipu: return "glm-5.4"
        case .volcengine: return "doubao-seed-code"
        }
    }

    public var defaultEffort: String { "high" }

    public var allowsCustomModel: Bool {
        self != .deepseek
    }

    public var endpointOptions: [EndpointOption] {
        switch self {
        case .deepseek:
            return []
        case .kimi:
            return [
                EndpointOption(id: "moonshot-cn", label: "国内按量", baseURL: "https://api.moonshot.cn/v1", defaultModel: "kimi-k3.1-pro"),
                EndpointOption(id: "moonshot-ai", label: "国际按量", baseURL: "https://api.moonshot.ai/v1", defaultModel: "kimi-k3.1-pro"),
                EndpointOption(id: "kimi-coding-cn", label: "Kimi Coding", baseURL: "https://api.kimi.com/coding/v1", defaultModel: "k3.2-flash"),
                EndpointOption(id: "kimi-coding-ai", label: "Coding 国际", baseURL: "https://api.kimi.ai/coding/v1", defaultModel: "k3.2-flash")
            ]
        case .qwen:
            return [
                EndpointOption(id: "dashscope-cn", label: "百炼按量 (北京)", baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1", defaultModel: "qwen3.7-plus"),
                EndpointOption(id: "dashscope-coding-cn", label: "Coding Plan", baseURL: "https://coding.dashscope.aliyuncs.com/v1", defaultModel: "qwen3.7-plus"),
                EndpointOption(id: "dashscope-intl", label: "国际 (新加坡)", baseURL: "https://dashscope-intl.aliyuncs.com/compatible-mode/v1", defaultModel: "qwen3.7-plus"),
                EndpointOption(id: "dashscope-coding-intl", label: "Coding 国际", baseURL: "https://coding-intl.dashscope.aliyuncs.com/v1", defaultModel: "qwen3.7-plus")
            ]
        case .zhipu:
            return [
                EndpointOption(id: "bigmodel-cn", label: "BigModel (国内)", baseURL: "https://open.bigmodel.cn/api/v1", defaultModel: "glm-5.4"),
                EndpointOption(id: "zai-intl", label: "Z.ai (国际)", baseURL: "https://api.z.ai/api/v1", defaultModel: "glm-5.4")
            ]
        case .volcengine:
            return [
                EndpointOption(id: "ark-cn", label: "方舟按量 (北京)", baseURL: "https://ark.cn-beijing.volces.com/api/v3", defaultModel: "doubao-seed-code"),
                EndpointOption(id: "ark-coding-cn", label: "Coding Plan", baseURL: "https://ark.cn-beijing.volces.com/api/coding/v3", defaultModel: "doubao-seed-code")
            ]
        }
    }

    public func makeProvider() -> Provider {
        var provider = Provider()
        provider.name = displayName
        provider.baseURL = defaultBaseURL
        provider.model = defaultModel
        provider.effort = defaultEffort
        return provider
    }
}

public struct Provider: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var name = "DeepSeek"
    public var baseURL = "https://api.deepseek.com"
    public var model = "deepseek-flash"
    public var effort = "high"

    public init() {}

    public static func preset(_ preset: ProviderPreset) -> Provider {
        preset.makeProvider()
    }

    public var normalizedBaseURL: String {
        var url = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while url.hasSuffix("/") { url.removeLast() }
        return url
    }

    private var parsedComponents: URLComponents? {
        guard let parts = URLComponents(string: normalizedBaseURL),
              parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil else {
            return nil
        }
        return parts
    }

    private var normalizedHost: String? {
        parsedComponents?.host?.lowercased()
    }

    private var normalizedPath: String {
        var path = parsedComponents?.path ?? ""
        while path.hasSuffix("/") { path.removeLast() }
        return path
    }

    public var preset: ProviderPreset? {
        guard let host = normalizedHost else { return nil }
        return Self.preset(forHost: host)
    }

    private static func preset(forHost host: String) -> ProviderPreset? {
        if host == "api.deepseek.com" {
            return .deepseek
        }
        if host == "api.moonshot.cn" || host == "api.moonshot.ai"
            || host == "api.kimi.com" || host == "api.kimi.ai" {
            return .kimi
        }
        if host == "dashscope.aliyuncs.com" || host == "dashscope-intl.aliyuncs.com"
            || host == "dashscope-us.aliyuncs.com"
            || host == "coding.dashscope.aliyuncs.com" || host == "coding-intl.dashscope.aliyuncs.com"
            || isDashScopeWorkspaceHost(host) {
            return .qwen
        }
        if host == "open.bigmodel.cn" || host == "api.z.ai" {
            return .zhipu
        }
        if isVolcengineArkHost(host) {
            return .volcengine
        }
        return nil
    }

    private static func isDashScopeWorkspaceHost(_ host: String) -> Bool {
        let suffix = ".maas.aliyuncs.com"
        guard host.hasSuffix(suffix) else { return false }
        let prefix = String(host.dropLast(suffix.count))
        return !prefix.isEmpty && !prefix.hasPrefix(".") && !prefix.hasSuffix(".")
    }

    private static func isVolcengineArkHost(_ host: String) -> Bool {
        guard host.hasPrefix("ark.") else { return false }
        for suffix in [".volces.com", ".bytepluses.com"] where host.hasSuffix(suffix) {
            let middle = host.dropFirst("ark.".count).dropLast(suffix.count)
            return !middle.isEmpty && !middle.contains(".")
        }
        return false
    }

    public var isDeepSeek: Bool { preset == .deepseek }

    public var isCodingPlanEndpoint: Bool {
        guard let host = normalizedHost else { return false }
        switch preset {
        case .kimi:
            return host == "api.kimi.com" || host == "api.kimi.ai"
        case .qwen:
            return host == "coding.dashscope.aliyuncs.com" || host == "coding-intl.dashscope.aliyuncs.com"
        case .volcengine:
            return normalizedPath == "/api/coding/v3"
        case .zhipu:
            return normalizedPath == "/api/coding/paas/v4"
        default:
            return false
        }
    }

    public var allowsCustomModel: Bool {
        preset?.allowsCustomModel ?? true
    }

    public var efforts: [String] {
        switch preset {
        case .deepseek:
            return ["low", "high", "max"]
        case .kimi, .qwen:
            return ["low", "medium", "high", "max"]
        case .zhipu, .volcengine, nil:
            return ["low", "medium", "high"]
        }
    }

    public var presetModels: [String] {
        switch preset {
        case .deepseek:
            return ["deepseek-flash", "deepseek-v4-pro"]
        case .kimi:
            return isCodingPlanEndpoint
                ? ["k3.2-flash", "kimi-k3.1-pro"]
                : ["kimi-k3.1-pro", "kimi-k3.1-pro-highspeed"]
        case .qwen:
            return isCodingPlanEndpoint
                ? ["qwen3.7-plus", "qwen3.6-plus"]
                : ["qwen3.7-plus", "qwen4-max"]
        case .zhipu:
            return ["glm-5.4", "glm-5.3-flash"]
        case .volcengine:
            return ["doubao-seed-code", "doubao-seed-2.0-code"]
        case nil:
            return []
        }
    }

    public var supportsParallelToolCalls: Bool {
        preset != nil
    }

    public var contextWindow: Int {
        switch preset {
        case .deepseek, .kimi:
            return 1_048_576
        case .qwen:
            return 1_000_000
        case .zhipu:
            let lower = model.lowercased()
            return (lower.hasPrefix("glm-5.4") || lower.hasPrefix("glm-5.3")) ? 1_048_576 : 200_000
        case .volcengine:
            return 262_144
        case nil:
            return 128_000
        }
    }

    public var supportsImageInput: Bool {
        switch preset {
        case .deepseek:
            return model == "deepseek-flash"
        case .kimi, .qwen, .volcengine:
            return true
        case .zhipu:
            return model.lowercased().hasPrefix("glm-5.4")
        case nil:
            return false
        }
    }

    private var resolvedClaudeEndpoint: String? {
        guard let host = normalizedHost, let preset = Self.preset(forHost: host) else { return nil }
        let path = normalizedPath
        switch preset {
        case .deepseek:
            guard path.isEmpty || path == "/v1" else { return nil }
            return "https://api.deepseek.com/anthropic"
        case .kimi:
            if host == "api.moonshot.cn" || host == "api.moonshot.ai" {
                guard path.isEmpty || path == "/v1" else { return nil }
                return "https://\(host)/anthropic"
            }
            if host == "api.kimi.com" || host == "api.kimi.ai" {
                guard path == "/coding" || path == "/coding/v1" else { return nil }
                return "https://\(host)/coding"
            }
            return nil
        case .qwen:
            if host == "coding.dashscope.aliyuncs.com" || host == "coding-intl.dashscope.aliyuncs.com" {
                guard path == "/v1" || path == "/compatible-mode/v1" else { return nil }
                return "https://\(host)/apps/anthropic"
            }
            guard path == "/compatible-mode/v1" else { return nil }
            return "https://\(host)/apps/anthropic"
        case .zhipu:
            guard ["/api/v1", "/api/paas/v4", "/api/coding/paas/v4"].contains(path) else { return nil }
            return "https://\(host)/api/anthropic"
        case .volcengine:
            if path == "/api/coding/v3" {
                return "https://\(host)/api/coding"
            }
            if path == "/api/v3" || path == "/api/plan/v3" {
                return "https://\(host)/api/compatible"
            }
            return nil
        }
    }

    public static func isSupportedClaudeEndpoint(_ endpoint: String) -> Bool {
        var trimmed = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard let parts = URLComponents(string: trimmed),
              parts.scheme?.lowercased() == "https",
              let host = parts.host?.lowercased(), !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil else {
            return false
        }
        var path = parts.path
        while path.hasSuffix("/") { path.removeLast() }
        guard let preset = Self.preset(forHost: host) else { return false }
        switch preset {
        case .deepseek:
            return path == "/anthropic"
        case .kimi:
            if host == "api.moonshot.cn" || host == "api.moonshot.ai" {
                return path == "/anthropic"
            }
            return path == "/coding"
        case .qwen:
            return path == "/apps/anthropic"
        case .zhipu:
            return path == "/api/anthropic"
        case .volcengine:
            return path == "/api/compatible" || path == "/api/coding"
        }
    }

    public var supportsClaude: Bool {
        resolvedClaudeEndpoint != nil
    }

    public func claudeEndpoint() throws -> String {
        let validated = try self.validated()
        guard let endpoint = validated.resolvedClaudeEndpoint else {
            throw SwitcherError("Claude 仅支持 DeepSeek、Kimi、通义千问、智谱 GLM 或火山方舟官方服务地址。")
        }
        return endpoint
    }

    public func claudeCodeModel() throws -> String {
        let validated = try self.validated()
        guard validated.supportsClaude else {
            throw SwitcherError("Claude 仅支持 DeepSeek、Kimi、通义千问、智谱 GLM 或火山方舟官方服务地址。")
        }
        if validated.preset == .deepseek {
            guard validated.presetModels.contains(validated.model) else {
                throw SwitcherError("请选择 DeepSeek Flash 或 V4 Pro。")
            }
            return validated.model == "deepseek-flash" ? "deepseek-flash[1m]" : validated.model
        }
        return validated.model
    }

    public func claudeRoleModels() throws -> ClaudeRoleModels {
        let validated = try self.validated()
        let primary = try validated.claudeCodeModel()
        switch validated.preset {
        case .deepseek:
            let sonnet = validated.model == "deepseek-v4-pro" ? "deepseek-v4-pro" : "deepseek-flash[1m]"
            return ClaudeRoleModels(
                primary: primary,
                opus: "deepseek-v4-pro",
                sonnet: sonnet,
                haiku: "deepseek-flash[1m]",
                subagent: "deepseek-flash[1m]"
            )
        case .kimi:
            if !validated.isCodingPlanEndpoint && ["kimi-k3.1-pro", "kimi-k3.1-pro-highspeed"].contains(validated.model) {
                return ClaudeRoleModels(
                    primary: primary,
                    opus: "kimi-k3.1-pro",
                    sonnet: primary,
                    haiku: "kimi-k3.1-pro-highspeed",
                    subagent: "kimi-k3.1-pro-highspeed"
                )
            }
            return ClaudeRoleModels(primary: primary, opus: primary, sonnet: primary, haiku: primary, subagent: primary)
        case .qwen:
            if !validated.isCodingPlanEndpoint && ["qwen3.7-plus", "qwen4-max"].contains(validated.model) {
                return ClaudeRoleModels(
                    primary: primary,
                    opus: "qwen4-max",
                    sonnet: primary,
                    haiku: "qwen3.7-plus",
                    subagent: "qwen3.7-plus"
                )
            }
            return ClaudeRoleModels(primary: primary, opus: primary, sonnet: primary, haiku: primary, subagent: primary)
        case .zhipu:
            if ["glm-5.4", "glm-5.3-flash"].contains(validated.model) {
                return ClaudeRoleModels(
                    primary: primary,
                    opus: "glm-5.4",
                    sonnet: primary,
                    haiku: "glm-5.3-flash",
                    subagent: "glm-5.3-flash"
                )
            }
            return ClaudeRoleModels(primary: primary, opus: primary, sonnet: primary, haiku: primary, subagent: primary)
        case .volcengine:
            return ClaudeRoleModels(primary: primary, opus: primary, sonnet: primary, haiku: primary, subagent: primary)
        case nil:
            throw SwitcherError("Claude 仅支持 DeepSeek、Kimi、通义千问、智谱 GLM 或火山方舟官方服务地址。")
        }
    }

    public static func canonicalModel(fromClaudeModel model: String) -> String {
        if model.hasSuffix("[1m]") {
            return String(model.dropLast(4))
        }
        return model
    }

    public func validated() throws -> Provider {
        var result = self
        result.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        result.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        result.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.name.isEmpty, !result.model.isEmpty else {
            throw SwitcherError("请填写配置名称和模型 ID。")
        }
        guard let parts = URLComponents(string: result.baseURL), parts.scheme == "https",
              let host = parts.host, !host.isEmpty, parts.url != nil,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil else {
            throw SwitcherError("请输入 HTTPS 服务地址，不要包含用户名、密码、查询参数或片段。")
        }
        while result.baseURL.hasSuffix("/") { result.baseURL.removeLast() }
        guard !["/responses", "/chat/completions", "/models", "/messages"].contains(where: result.baseURL.hasSuffix) else {
            throw SwitcherError("请填写服务根地址，不要包含具体接口路径。")
        }
        guard result.efforts.contains(effort) else { throw SwitcherError("请选择支持的推理强度。") }
        return result
    }
}

enum CodexConfig {
    static let identifier = "ai_switcher"
    static let keys = ["model", "model_provider", "model_reasoning_effort", "model_catalog_json"]

    static func parse(_ text: String) throws -> TOMLTable {
        do { return try TOMLTable(string: text) }
        catch { throw SwitcherError("无法解析 Codex 的 TOML 配置，已停止切换。") }
    }

    static func apply(_ provider: Provider, to table: TOMLTable, authCommand: String) throws {
        let profile = try provider.validated()
        guard table["model_providers"] == nil || table["model_providers"]?.table != nil else {
            throw SwitcherError("现有服务商配置格式不正确。")
        }
        let providers = table["model_providers"]?.table ?? TOMLTable()
        let auth = TOMLTable(["command": authCommand, "args": TOMLArray(["--codex-auth", profile.id.uuidString])])
        providers[identifier] = TOMLTable([
            "name": profile.name, "base_url": profile.baseURL, "wire_api": "responses", "auth": auth
        ])
        table["model_providers"] = providers
        table["model"] = profile.model
        table["model_provider"] = identifier
        table["model_reasoning_effort"] = profile.effort
    }
}
