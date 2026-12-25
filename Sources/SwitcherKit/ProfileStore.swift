import Darwin
import Foundation
import Security

public struct ProfileStore {
    public let config: ConfigStore
    public let claude: ClaudeConfigStore
    private var list: URL { config.directory.appendingPathComponent("providers.json") }

    public init(config: ConfigStore, claude: ClaudeConfigStore? = nil) {
        self.config = config
        self.claude = claude ?? ClaudeConfigStore(
            home: config.home.deletingLastPathComponent().appendingPathComponent(".claude-\(config.home.lastPathComponent)"),
            directory: config.directory,
            authCommand: config.authCommand
        )
    }

    public static var local: ProfileStore {
        let files = FileManager.default
        let base = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let support = base.appendingPathComponent("AI Switcher")
        let executable = Bundle.main.executableURL!.path
        let codexHome = ProcessInfo.processInfo.environment["CODEX_HOME"].flatMap { path in
            path.hasPrefix("/") ? URL(fileURLWithPath: path) : nil
        } ?? files.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        let claudeHome = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"].flatMap { path in
            path.hasPrefix("/") ? URL(fileURLWithPath: path) : nil
        } ?? files.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
        return ProfileStore(
            config: ConfigStore(home: codexHome, directory: support, authCommand: executable),
            claude: ClaudeConfigStore(home: claudeHome, directory: support, authCommand: executable)
        )
    }

    public func load() throws -> [Provider] {
        guard FileManager.default.fileExists(atPath: list.path) else { return [] }
        return try JSONDecoder().decode([Provider].self, from: Data(contentsOf: list))
    }

    private func write(_ profiles: [Provider]) throws {
        try FileManager.default.createDirectory(at: config.directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(profiles).write(to: list, options: .atomic)
    }

    public func validateKey(_ input: String) throws -> String {
        let key = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            throw SwitcherError("请输入 API Key。")
        }
        guard key.unicodeScalars.allSatisfy({ (33...126).contains($0.value) }) else {
            throw SwitcherError("API Key 中不能有空格、换行或非英文字符。")
        }
        return key
    }

    public func key(for draft: Provider, input: String) throws -> String {
        let profile = try draft.validated()
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return try validateKey(trimmed)
        }
        guard let existing = try load().first(where: { $0.id == profile.id }) else {
            throw SwitcherError("请输入 API Key。")
        }
        guard existing.baseURL == profile.baseURL else {
            throw SwitcherError("服务地址已改变，请重新输入对应的 API Key。")
        }
        return try Keychain.read(profile.id)
    }

    public func storedKey(for id: UUID) throws -> String {
        guard try load().contains(where: { $0.id == id }) else {
            throw SwitcherError("找不到对应的服务商配置。")
        }
        return try Keychain.read(id)
    }

    public func updateKey(for id: UUID, input: String) throws {
        guard try load().contains(where: { $0.id == id }) else {
            throw SwitcherError("找不到对应的服务商配置，请先保存服务商。")
        }
        let value = try validateKey(input)
        try Keychain.replace(value, id: id)
    }

    public func updateEffort(for id: UUID, effort: String) throws -> Provider {
        var profiles = try load()
        guard let index = profiles.firstIndex(where: { $0.id == id }) else {
            throw SwitcherError("找不到对应的服务商配置。")
        }
        guard profiles[index].efforts.contains(effort) else {
            throw SwitcherError("请选择支持的推理强度。")
        }
        profiles[index].effort = effort
        try write(profiles)
        return profiles[index]
    }

    private func isActive(_ id: UUID) throws -> Bool {
        if try config.activeID() == id { return true }
        if try claude.activeID() == id { return true }
        return false
    }

    public func save(_ draft: Provider, input: String) throws -> Provider {
        var profile = try draft.validated()
        let existingID = profile.id
        guard try !isActive(existingID) else { throw SwitcherError("请先恢复原始配置，再编辑正在使用的服务商。") }
        var profiles = try load()
        let index = profiles.firstIndex(where: { $0.id == existingID })
        let value = try key(for: profile, input: input)
        if index != nil && !input.isEmpty { profile.id = UUID() }
        if let index { profiles[index] = profile } else { profiles.append(profile) }
        let newKey = index == nil || profile.id != existingID
        if newKey { try Keychain.add(value, id: profile.id) }
        do { try write(profiles) }
        catch {
            if newKey { try? Keychain.remove(profile.id) }
            throw error
        }
        if profile.id != existingID { try Keychain.remove(existingID) }
        return profile
    }

    public func delete(_ id: UUID) throws {
        guard try !isActive(id) else { throw SwitcherError("请先恢复原始配置，再删除正在使用的服务商。") }
        let profiles = try load()
        try write(profiles.filter { $0.id != id })
        do { try Keychain.remove(id) }
        catch { try write(profiles); throw error }
    }

    private func matchesSignature(_ pid: pid_t, requirement requirementString: String) -> Bool {
        var caller: SecCode?
        var requirement: SecRequirement?
        let attributes = [kSecGuestAttributePid as String: NSNumber(value: pid)] as CFDictionary
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &caller) == errSecSuccess, let caller,
              SecRequirementCreateWithString(requirementString as CFString, [], &requirement) == errSecSuccess, let requirement,
              SecCodeCheckValidity(caller, [], requirement) == errSecSuccess else {
            return false
        }
        return true
    }

    private func parentPID(of pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = MemoryLayout<proc_bsdinfo>.stride
        let result = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(size))
        guard result == size else { return nil }
        return pid_t(info.pbi_ppid)
    }

    public func supplyCodexCredential(id: UUID) throws {
        let signature = "anchor apple generic and certificate leaf[subject.OU] = \"2DC432GLL2\" and (identifier \"codex\" or identifier \"com.openai.codex\")"
        guard isatty(STDOUT_FILENO) == 0,
              matchesSignature(getppid(), requirement: signature),
              try config.activeProfile(in: load())?.id == id else {
            throw SwitcherError("无法确认 Codex 客户端或配置。")
        }
        try FileHandle.standardOutput.write(contentsOf: Data(Keychain.read(id).utf8))
    }

    public func supplyClaudeCredential(id: UUID) throws {
        let anthropicSignature = "anchor apple generic and certificate leaf[subject.OU] = \"Q6L2SF6YDW\" and (identifier \"com.anthropic.claude-code\" or identifier \"com.anthropic.claudefordesktop\" or identifier \"claude\")"
        let shellSignature = "anchor apple and (identifier \"com.apple.sh\" or identifier \"com.apple.zsh\")"
        let directParent = getppid()
        let validCaller = matchesSignature(directParent, requirement: anthropicSignature) ||
            (matchesSignature(directParent, requirement: shellSignature) &&
             parentPID(of: directParent).map { matchesSignature($0, requirement: anthropicSignature) } == true)
        guard isatty(STDOUT_FILENO) == 0,
              validCaller,
              try claude.activeProfile(in: load())?.id == id else {
            throw SwitcherError("无法确认 Claude 客户端或配置。")
        }
        try FileHandle.standardOutput.write(contentsOf: Data((try Keychain.read(id) + "\n").utf8))
    }
}

private enum Keychain {
    static func query(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "local.aiswitcher.provider",
         kSecAttrAccount as String: id.uuidString]
    }

    static func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else {
            throw SwitcherError("无法访问钥匙串（\(status)），请检查授权或重新填写 API Key。")
        }
    }

    static func read(_ id: UUID) throws -> String {
        var request = query(id)
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        try check(SecItemCopyMatching(request as CFDictionary, &result))
        guard let data = result as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty else {
            throw SwitcherError("请重新填写 API Key。")
        }
        return key
    }

    static func add(_ key: String, id: UUID) throws {
        var request = query(id)
        request[kSecValueData as String] = Data(key.utf8)
        request[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        try check(SecItemAdd(request as CFDictionary, nil))
    }

    static func replace(_ key: String, id: UUID) throws {
        let update: [String: Any] = [
            kSecValueData as String: Data(key.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status = SecItemUpdate(query(id) as CFDictionary, update as CFDictionary)
        if status == errSecSuccess { return }
        if status != errSecItemNotFound {
            _ = SecItemDelete(query(id) as CFDictionary)
        }
        try add(key, id: id)
    }

    static func remove(_ id: UUID) throws {
        let status = SecItemDelete(query(id) as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }
}