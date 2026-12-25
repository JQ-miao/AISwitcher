import Foundation

public struct ClaudeConfigStore {
    public let home: URL
    public let directory: URL
    public let authCommand: String
    public var settingsURL: URL { home.appendingPathComponent("settings.json") }
    private var backup: URL { directory.appendingPathComponent("claude-original.json") }
    private let files = FileManager.default

    private struct Baseline: Codable {
        let home: URL
        let original: Data?
    }

    private static let managedTopKeys = ["apiKeyHelper", "model", "effortLevel"]
    private static let managedEnvKeys = [
        "ANTHROPIC_BASE_URL",
        "ANTHROPIC_MODEL",
        "ANTHROPIC_DEFAULT_OPUS_MODEL",
        "ANTHROPIC_DEFAULT_SONNET_MODEL",
        "ANTHROPIC_DEFAULT_HAIKU_MODEL",
        "CLAUDE_CODE_SUBAGENT_MODEL",
        "CLAUDE_CODE_EFFORT_LEVEL",
        "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC",
        "ANTHROPIC_API_KEY",
        "ANTHROPIC_AUTH_TOKEN",
        "ANTHROPIC_SMALL_FAST_MODEL"
    ]

    public init(home: URL, directory: URL, authCommand: String) {
        self.home = home
        self.directory = directory
        self.authCommand = authCommand
    }

    public static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public func helperCommand(for id: UUID) -> String {
        "exec \(Self.shellQuote(authCommand)) --claude-auth \(id.uuidString)"
    }

    private func readSettings() throws -> Data? {
        if (try? files.destinationOfSymbolicLink(atPath: settingsURL.path)) != nil {
            throw SwitcherError("Claude 配置是符号链接，切换器不会覆盖它。")
        }
        return files.fileExists(atPath: settingsURL.path) ? try Data(contentsOf: settingsURL) : nil
    }

    private func parseObject(_ data: Data?) throws -> [String: Any] {
        guard let data, !data.isEmpty else { return [:] }
        let trimmed = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmed else {
            throw SwitcherError("Claude 配置不是 UTF-8 格式。")
        }
        if trimmed.isEmpty { return [:] }
        guard let parsed = try? JSONSerialization.jsonObject(with: data),
              let object = parsed as? [String: Any] else {
            throw SwitcherError("无法解析 Claude 的 JSON 配置，已停止切换。")
        }
        return object
    }

    private func baseline() throws -> Baseline? {
        guard files.fileExists(atPath: backup.path) else { return nil }
        let result = try JSONDecoder().decode(Baseline.self, from: Data(contentsOf: backup))
        guard result.home.standardizedFileURL.path == home.standardizedFileURL.path else {
            throw SwitcherError("Claude 配置目录已变化，请先在原目录恢复配置。")
        }
        return result
    }

    private func parseManagedID(from helper: String) -> UUID? {
        let marker = " --claude-auth "
        guard let range = helper.range(of: marker) else { return nil }
        let uuidString = String(helper[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        return UUID(uuidString: uuidString)
    }

    private func activeID(in object: [String: Any]) throws -> UUID? {
        guard let helper = object["apiKeyHelper"] as? String else { return nil }
        guard helper.contains("--claude-auth") else { return nil }
        guard let id = parseManagedID(from: helper),
              let env = object["env"] as? [String: Any],
              let baseURL = env["ANTHROPIC_BASE_URL"] as? String,
              Provider.isSupportedClaudeEndpoint(baseURL) else {
            throw SwitcherError("检测到异常或已被修改的 Claude 切换配置，已停止自动覆盖。")
        }
        return id
    }

    public func activeID() throws -> UUID? {
        try activeID(in: parseObject(try readSettings()))
    }

    public func activeProfile(in profiles: [Provider]) throws -> Provider? {
        let parsed = try parseObject(try readSettings())
        guard let id = try activeID(in: parsed) else { return nil }
        guard var profile = profiles.first(where: { $0.id == id }),
              profile.supportsClaude,
              let env = parsed["env"] as? [String: Any],
              let endpoint = env["ANTHROPIC_BASE_URL"] as? String,
              endpoint == (try profile.claudeEndpoint()) else {
            throw SwitcherError("当前 Claude 服务商与已保存的配置不匹配，请恢复原始配置。")
        }
        let rawModel = (parsed["model"] as? String) ?? (env["ANTHROPIC_MODEL"] as? String)
        if let rawModel, !rawModel.isEmpty {
            profile.model = Provider.canonicalModel(fromClaudeModel: rawModel)
        }
        if let effort = (parsed["effortLevel"] as? String) ?? (env["CLAUDE_CODE_EFFORT_LEVEL"] as? String),
           profile.efforts.contains(effort) {
            profile.effort = effort
        }
        return profile
    }

    public func hasExpectedHelperPath() throws -> Bool {
        let parsed = try parseObject(try readSettings())
        guard let id = try activeID(in: parsed),
              let helper = parsed["apiKeyHelper"] as? String else { return true }
        return helper == helperCommand(for: id)
    }

    private func serialize(_ object: [String: Any]) throws -> Data {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        var result = data
        result.append(0x0A)
        return result
    }

    private func replace(_ content: Data?, expected: Data?) throws {
        guard try readSettings() == expected else {
            throw SwitcherError("Claude 配置刚被其他应用修改，请重新切换。")
        }
        if let content {
            let temporary = home.appendingPathComponent(".ai-switcher-claude-\(UUID()).tmp")
            defer { try? files.removeItem(at: temporary) }
            guard files.createFile(atPath: temporary.path, contents: content, attributes: [.posixPermissions: 0o600]),
                  rename(temporary.path, settingsURL.path) == 0 else {
                throw SwitcherError("无法写入 Claude 配置。")
            }
        } else if expected != nil {
            try files.removeItem(at: settingsURL)
        }
    }

    public func switchTo(_ profile: Provider) throws {
        let profile = try profile.validated()
        let endpoint = try profile.claudeEndpoint()
        let roles = try profile.claudeRoleModels()
        let current = try readSettings()
        var parsed = try parseObject(current)
        let active = try activeID(in: parsed)
        let saved = try baseline()
        if active != nil && saved == nil {
            throw SwitcherError("找不到 Claude 原始配置备份，已停止切换。")
        }
        if active == nil, let saved, saved.original != current {
            throw SwitcherError("当前 Claude 配置与上次备份不一致，请先检查原始备份。")
        }
        if let existingEnv = parsed["env"], !(existingEnv is [String: Any]) {
            throw SwitcherError("现有 Claude 配置的 env 字段格式不正确。")
        }
        var env = (parsed["env"] as? [String: Any]) ?? [:]
        env["ANTHROPIC_BASE_URL"] = endpoint
        env["ANTHROPIC_MODEL"] = roles.primary
        env["ANTHROPIC_DEFAULT_OPUS_MODEL"] = roles.opus
        env["ANTHROPIC_DEFAULT_SONNET_MODEL"] = roles.sonnet
        env["ANTHROPIC_DEFAULT_HAIKU_MODEL"] = roles.haiku
        env["CLAUDE_CODE_SUBAGENT_MODEL"] = roles.subagent
        env["CLAUDE_CODE_EFFORT_LEVEL"] = profile.effort
        env["CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC"] = "1"
        env.removeValue(forKey: "ANTHROPIC_API_KEY")
        env.removeValue(forKey: "ANTHROPIC_AUTH_TOKEN")
        env.removeValue(forKey: "ANTHROPIC_SMALL_FAST_MODEL")

        parsed["apiKeyHelper"] = helperCommand(for: profile.id)
        parsed["model"] = roles.primary
        parsed["effortLevel"] = profile.effort
        parsed["env"] = env

        let updated = try serialize(parsed)
        guard try activeID(in: parseObject(updated)) == profile.id else {
            throw SwitcherError("新的 Claude 配置校验失败。")
        }
        for folder in [home, directory] {
            try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        if saved == nil {
            let data = try JSONEncoder().encode(Baseline(home: home, original: current))
            try data.write(to: backup, options: .withoutOverwriting)
        }
        try replace(updated, expected: current)
    }

    public func restore() throws {
        guard let saved = try baseline() else { throw SwitcherError("没有需要恢复的 Claude 配置。") }
        let current = try readSettings()
        var parsed = try parseObject(current)
        if try activeID(in: parsed) != nil {
            let original = try parseObject(saved.original)
            for key in Self.managedTopKeys {
                parsed.removeValue(forKey: key)
                if let value = original[key] { parsed[key] = value }
            }
            if var env = parsed["env"] as? [String: Any] {
                let originalEnv = original["env"] as? [String: Any]
                for key in Self.managedEnvKeys {
                    env.removeValue(forKey: key)
                    if let value = originalEnv?[key] { env[key] = value }
                }
                if env.isEmpty && original["env"] == nil {
                    parsed.removeValue(forKey: "env")
                } else {
                    parsed["env"] = env
                }
            }
            let exact = NSDictionary(dictionary: parsed).isEqual(to: original)
            let content = exact ? saved.original : try serialize(parsed)
            _ = try parseObject(content)
            try replace(content, expected: current)
        } else if current != saved.original {
            throw SwitcherError("当前 Claude 配置已由其他工具接管，未覆盖。")
        }
        try files.removeItem(at: backup)
    }
}
