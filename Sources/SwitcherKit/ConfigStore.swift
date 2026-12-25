import Foundation
import TOMLKit

public struct ConfigStore {
    public let home: URL
    public let directory: URL
    public let authCommand: String
    private var config: URL { home.appendingPathComponent("config.toml") }
    private var backup: URL { directory.appendingPathComponent("original.json") }
    private let files = FileManager.default

    private struct Baseline: Codable {
        let home: URL
        let original: Data?
    }

    public init(home: URL, directory: URL, authCommand: String) {
        self.home = home
        self.directory = directory
        self.authCommand = authCommand
    }

    private func readConfig() throws -> Data? {
        if (try? files.destinationOfSymbolicLink(atPath: config.path)) != nil {
            throw SwitcherError("Codex 配置是符号链接，切换器不会覆盖它。")
        }
        return files.fileExists(atPath: config.path) ? try Data(contentsOf: config) : nil
    }

    private func table(_ data: Data?) throws -> TOMLTable {
        guard let text = String(data: data ?? Data(), encoding: .utf8) else {
            throw SwitcherError("Codex 配置不是 UTF-8 格式。")
        }
        return try CodexConfig.parse(text)
    }

    private func baseline() throws -> Baseline? {
        guard files.fileExists(atPath: backup.path) else { return nil }
        let result = try JSONDecoder().decode(Baseline.self, from: Data(contentsOf: backup))
        guard result.home.standardizedFileURL.path == home.standardizedFileURL.path else {
            throw SwitcherError("Codex 目录已变化，请先在原目录恢复配置。")
        }
        return result
    }

    private func activeID(in table: TOMLTable) throws -> UUID? {
        let section = table["model_providers"]?.table?[CodexConfig.identifier]
        if section == nil && table["model_provider"]?.string != CodexConfig.identifier { return nil }
        guard table["model_provider"]?.string == CodexConfig.identifier,
              let path = table["model_catalog_json"]?.string,
              let id = UUID(uuidString: URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent),
              path == catalog(id).path, section?.table != nil else {
            throw SwitcherError("检测到同名或已被修改的服务商配置，已停止自动覆盖。")
        }
        return id
    }

    public func activeID() throws -> UUID? { try activeID(in: table(readConfig())) }

    public func activeProfile(in profiles: [Provider]) throws -> Provider? {
        let parsed = try table(readConfig())
        guard let id = try activeID(in: parsed) else { return nil }
        guard var profile = profiles.first(where: { $0.id == id }),
              let section = parsed["model_providers"]?.table?[CodexConfig.identifier]?.table,
              section["base_url"]?.string == profile.baseURL,
              let model = parsed["model"]?.string else {
            throw SwitcherError("当前服务商与已保存的配置不匹配，请恢复原始配置。")
        }
        profile.model = model
        if let effort = parsed["model_reasoning_effort"]?.string, profile.efforts.contains(effort) {
            profile.effort = effort
        }
        return profile
    }

    private func catalog(_ id: UUID) -> URL { directory.appendingPathComponent("\(id).json") }

    private func modelCatalog(_ profile: Provider) throws -> Data {
        let model: [String: Any] = [
            "slug": profile.model, "display_name": profile.model, "description": profile.name,
            "default_reasoning_level": profile.effort,
            "supported_reasoning_levels": profile.efforts.map { ["effort": $0, "description": $0.capitalized] },
            "shell_type": "shell_command", "visibility": "list", "supported_in_api": true, "priority": 1,
            "base_instructions": "You are a coding assistant. Help the user with their project and respect workspace instructions.",
            "supports_reasoning_summaries": false, "support_verbosity": false, "prefer_websockets": false,
            "truncation_policy": ["mode": "tokens", "limit": 10000],
            "supports_parallel_tool_calls": profile.supportsParallelToolCalls,
            "context_window": profile.contextWindow,
            "input_modalities": profile.supportsImageInput ? ["text", "image"] : ["text"],
            "apply_patch_tool_type": "freeform", "experimental_supported_tools": [String]()
        ]
        return try JSONSerialization.data(withJSONObject: ["models": [model]], options: [.sortedKeys])
    }

    private func replace(_ content: Data?, expected: Data?) throws {
        guard try readConfig() == expected else { throw SwitcherError("配置刚被其他应用修改，请重新切换。") }
        if let content {
            let temporary = home.appendingPathComponent(".ai-switcher-\(UUID()).tmp")
            defer { try? files.removeItem(at: temporary) }
            guard files.createFile(atPath: temporary.path, contents: content, attributes: [.posixPermissions: 0o600]),
                  rename(temporary.path, config.path) == 0 else { throw SwitcherError("无法写入 Codex 配置。") }
        } else if expected != nil {
            try files.removeItem(at: config)
        }
    }

    public func switchTo(_ profile: Provider) throws {
        let profile = try profile.validated()
        let current = try readConfig()
        let parsed = try table(current)
        let active = try activeID(in: parsed)
        let saved = try baseline()
        if active != nil && saved == nil { throw SwitcherError("找不到原始配置备份，已停止切换。") }
        if active == nil, let saved, saved.original != current {
            throw SwitcherError("当前配置与上次备份不一致，请先检查原始备份。")
        }
        try CodexConfig.apply(profile, to: parsed, authCommand: authCommand)
        parsed["model_catalog_json"] = catalog(profile.id).path
        let updated = Data((parsed.convert(to: .toml) + "\n").utf8)
        guard try activeID(in: table(updated)) == profile.id else { throw SwitcherError("新配置校验失败。") }
        for folder in [home, directory] {
            try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try modelCatalog(profile).write(to: catalog(profile.id), options: .atomic)
        if saved == nil {
            let data = try JSONEncoder().encode(Baseline(home: home, original: current))
            try data.write(to: backup, options: .withoutOverwriting)
        }
        try replace(updated, expected: current)
    }

    public func restore() throws {
        guard let saved = try baseline() else { throw SwitcherError("没有需要恢复的配置。") }
        let current = try readConfig()
        let parsed = try table(current)
        if try activeID(in: parsed) != nil {
            let original = try table(saved.original)
            for key in CodexConfig.keys {
                parsed.remove(at: key)
                if let value = original[key] { parsed[key] = value }
            }
            if let providers = parsed["model_providers"]?.table {
                providers.remove(at: CodexConfig.identifier)
                if providers.isEmpty && original["model_providers"] == nil { parsed.remove(at: "model_providers") }
                else { parsed["model_providers"] = providers }
            }
            let merged = parsed.convert(to: .toml)
            let exact = merged == original.convert(to: .toml)
            let content = exact ? saved.original : Data((merged + "\n").utf8)
            _ = try table(content)
            try replace(content, expected: current)
        } else if current != saved.original {
            throw SwitcherError("当前配置已由其他工具接管，未覆盖。")
        }
        try files.removeItem(at: backup)
    }
}