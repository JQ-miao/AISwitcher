import AppKit
import Darwin
import SwitcherKit

enum AIClient: String, CaseIterable, Identifiable {
    case codex
    case claude

    var id: String { rawValue }

    var title: String {
        switch self {
        case .codex: return "ChatGPT"
        case .claude: return "Claude"
        }
    }

    var modeLabel: String {
        switch self {
        case .codex: return "Codex"
        case .claude: return "Code"
        }
    }

    var fullTitle: String { "\(title) · \(modeLabel)" }

    var bundleID: String? {
        switch self {
        case .codex: return "com.openai.codex"
        case .claude: return nil
        }
    }

    var appName: String {
        switch self {
        case .codex: return "ChatGPT"
        case .claude: return "Claude Code"
        }
    }

    var protocolName: String {
        switch self {
        case .codex: return "Responses API"
        case .claude: return "Anthropic API"
        }
    }

    var symbolName: String {
        switch self {
        case .codex: return "terminal.fill"
        case .claude: return "sparkles"
        }
    }
}

@MainActor
final class SwitchController: ObservableObject {
    let store = ProfileStore.local
    @Published private(set) var profiles: [Provider] = []
    @Published private(set) var codexActive: Provider?
    @Published private(set) var claudeActive: Provider?
    @Published private(set) var codexCanRestore = false
    @Published private(set) var claudeCanRestore = false
    @Published private(set) var codexRunning = false
    @Published private(set) var claudeRunning = false
    @Published var codexNeedsRestart = false
    @Published private(set) var codexHasPendingEffortRevert = false
    @Published private(set) var codexProblem: String?
    @Published private(set) var claudeProblem: String?
    @Published private(set) var busy = false
    @Published var message: String?
    @Published var problem: String?

    private var codexModelNeedsRestart = false
    private var codexEffortBeforeChange: (providerID: UUID, configEffort: String, savedEffort: String)?

    init() { refresh() }

    func active(for client: AIClient) -> Provider? {
        switch client {
        case .codex: return codexActive
        case .claude: return claudeActive
        }
    }

    func canRestore(for client: AIClient) -> Bool {
        switch client {
        case .codex: return codexCanRestore
        case .claude: return claudeCanRestore
        }
    }

    func isRunning(for client: AIClient) -> Bool {
        switch client {
        case .codex: return codexRunning
        case .claude: return claudeRunning
        }
    }

    func clientProblem(for client: AIClient) -> String? {
        switch client {
        case .codex: return codexProblem
        case .claude: return claudeProblem
        }
    }

    func isUsing(_ id: UUID) -> Bool {
        codexActive?.id == id || claudeActive?.id == id
    }

    func activeClients(for id: UUID) -> [AIClient] {
        AIClient.allCases.filter { active(for: $0)?.id == id }
    }

    var switchedCount: Int {
        (codexCanRestore ? 1 : 0) + (claudeCanRestore ? 1 : 0)
    }

    var claudeCompatibleProfiles: [Provider] {
        profiles.filter(\.supportsClaude)
    }

    func displayPath(for client: AIClient) -> String {
        let path: String
        switch client {
        case .codex:
            path = store.config.home.appendingPathComponent("config.toml").path
        case .claude:
            path = store.claude.settingsURL.path
        }
        return (path as NSString).abbreviatingWithTildeInPath
    }

    func refresh() {
        guard !busy else { return }
        refreshRunningStates()
        do {
            problem = nil
            profiles = try store.load()
        } catch {
            profiles = []
            codexActive = nil
            claudeActive = nil
            codexCanRestore = false
            claudeCanRestore = false
            problem = error.localizedDescription
            return
        }

        do {
            codexProblem = nil
            codexCanRestore = try store.config.activeID() != nil
            codexActive = try store.config.activeProfile(in: profiles)
        } catch {
            codexActive = nil
            codexProblem = error.localizedDescription
        }

        do {
            claudeProblem = nil
            claudeCanRestore = try store.claude.activeID() != nil
            claudeActive = try store.claude.activeProfile(in: profiles)
        } catch {
            claudeActive = nil
            claudeProblem = error.localizedDescription
        }
    }

    func refreshRunningStates() {
        codexRunning = runningCodexApp() != nil
        claudeRunning = runningClaudeCLI() != nil
        if !codexRunning {
            clearCodexRestartState()
        }
    }

    private func clearCodexRestartState() {
        codexModelNeedsRestart = false
        codexEffortBeforeChange = nil
        codexHasPendingEffortRevert = false
        codexNeedsRestart = false
    }

    func dismissFeedback() {
        if let revert = codexEffortBeforeChange {
            do {
                _ = try store.updateEffort(for: revert.providerID, effort: revert.savedEffort)
                if var activeProfile = active(for: .codex), activeProfile.id == revert.providerID {
                    activeProfile.effort = revert.configEffort
                    try update(activeProfile, for: .codex)
                }
            } catch {
                problem = error.localizedDescription
            }
            clearCodexRestartState()
            message = nil
            refresh()
            return
        }
        message = nil
        problem = nil
        clearCodexRestartState()
    }

    // MARK: - Direct Home Actions (One-click Apply / Launch / Wake / Effort)

    func applyAndOpen(_ target: Provider, for client: AIClient) {
        guard !busy else { return }
        refresh()

        busy = true
        message = nil
        problem = nil
        Task {
            do {
                _ = try store.key(for: target, input: "")
                try update(target, for: client)
                let modelTitle = AppTheme.modelTitle(target.model)
                do {
                    let woke = try await launchOrWake(for: client)
                    busy = false
                    refresh()
                    switch client {
                    case .codex:
                        if woke {
                            codexModelNeedsRestart = true
                            codexEffortBeforeChange = nil
                            codexHasPendingEffortRevert = false
                            codexNeedsRestart = true
                        } else {
                            clearCodexRestartState()
                        }
                        message = woke
                            ? "已应用 \(modelTitle) 并唤醒 ChatGPT，可点右侧「重启生效」立即加载。"
                            : "已应用 \(modelTitle) 并启动 ChatGPT。"
                    case .claude:
                        message = woke
                            ? "已应用 \(modelTitle) 并唤醒 Claude Code（新会话立即生效）。"
                            : "已应用 \(modelTitle) 并启动 Claude Code CLI。"
                    }
                } catch {
                    busy = false
                    refresh()
                    problem = "已更新 \(client.fullTitle) 配置，但未能启动：\(error.localizedDescription)"
                }
            } catch {
                busy = false
                refresh()
                problem = error.localizedDescription
            }
        }
    }

    func applyAndRestartCodex(_ target: Provider) {
        guard !busy else { return }
        refresh()

        let running = runningCodexApp()
        let appURL = codexApplicationURL()

        busy = true
        message = nil
        problem = nil
        Task {
            do {
                _ = try store.key(for: target, input: "")
                if let running {
                    try await terminateRunningApp(running, name: AIClient.codex.appName)
                }
                let previous = codexActive
                do {
                    try update(target, for: .codex)
                } catch {
                    if let appURL, running != nil {
                        try? await open(appURL, for: .codex)
                    }
                    throw error
                }
                if let appURL {
                    do {
                        try await open(appURL, for: .codex)
                    } catch {
                        try? update(previous, for: .codex)
                        throw SwitcherError("ChatGPT 未能重启，已回退到切换前的配置。")
                    }
                }
                busy = false
                clearCodexRestartState()
                refresh()
                let modelTitle = AppTheme.modelTitle(target.model)
                message = appURL != nil
                    ? "已切换到 \(modelTitle) 并重启 ChatGPT。"
                    : "已更新 ChatGPT · Codex 配置为 \(modelTitle)。"
            } catch {
                busy = false
                refresh()
                problem = error.localizedDescription
            }
        }
    }

    func restartCodex() {
        guard !busy else { return }
        let running = runningCodexApp()
        guard let appURL = codexApplicationURL() else {
            problem = "未找到 ChatGPT 应用，请确认已安装。"
            return
        }

        busy = true
        message = nil
        problem = nil
        Task {
            do {
                if let running {
                    try await terminateRunningApp(running, name: AIClient.codex.appName)
                }
                try await open(appURL, for: .codex)
                busy = false
                clearCodexRestartState()
                refresh()
                message = "已重启 ChatGPT，新配置已生效。"
            } catch {
                busy = false
                refresh()
                problem = error.localizedDescription
            }
        }
    }

    func openClient(_ client: AIClient) {
        guard !busy else { return }
        busy = true
        message = nil
        problem = nil
        Task {
            do {
                let woke = try await launchOrWake(for: client)
                busy = false
                refreshRunningStates()
                switch client {
                case .codex:
                    message = woke ? "已唤醒 ChatGPT。" : "已启动 ChatGPT。"
                case .claude:
                    message = woke ? "已唤醒 Claude Code 终端。" : "已在终端启动 Claude Code CLI。"
                }
            } catch {
                busy = false
                refreshRunningStates()
                problem = error.localizedDescription
            }
        }
    }

    func restoreClient(_ client: AIClient) {
        guard !busy else { return }
        refresh()
        guard canRestore(for: client) else { return }

        busy = true
        message = nil
        problem = nil
        Task {
            do {
                try update(nil, for: client)
                busy = false
                refresh()
                switch client {
                case .codex:
                    let stillRunning = runningCodexApp() != nil
                    if stillRunning {
                        codexModelNeedsRestart = true
                        codexEffortBeforeChange = nil
                        codexHasPendingEffortRevert = false
                        codexNeedsRestart = true
                    } else {
                        clearCodexRestartState()
                    }
                    message = stillRunning
                        ? "已恢复 ChatGPT · Codex 原始配置，可点右侧「重启生效」。"
                        : "已恢复 ChatGPT · Codex 原始配置。"
                case .claude:
                    message = "已恢复 Claude · Code 原始配置，新会话立即生效。"
                }
            } catch {
                busy = false
                refresh()
                problem = error.localizedDescription
            }
        }
    }

    func changeEffort(_ effort: String, for provider: Provider, client: AIClient) {
        guard !busy else { return }
        guard provider.efforts.contains(effort) else { return }
        refreshRunningStates()
        message = nil
        problem = nil
        do {
            if var activeProfile = active(for: client), activeProfile.id == provider.id {
                let previousConfigEffort = activeProfile.effort
                let previousSavedEffort = provider.effort
                guard previousConfigEffort != effort else { return }

                if client == .codex && codexRunning {
                    if let existingRevert = codexEffortBeforeChange,
                       existingRevert.providerID == provider.id,
                       existingRevert.configEffort == effort {
                        _ = try store.updateEffort(for: provider.id, effort: existingRevert.savedEffort)
                        activeProfile.effort = effort
                        try update(activeProfile, for: .codex)
                        codexEffortBeforeChange = nil
                        codexHasPendingEffortRevert = false
                        codexNeedsRestart = codexModelNeedsRestart
                        refresh()
                        if codexModelNeedsRestart {
                            message = "已恢复原推理强度，之前切换的模型仍可点「重启生效」。"
                        }
                        return
                    }

                    if codexEffortBeforeChange?.providerID != provider.id {
                        codexEffortBeforeChange = (
                            providerID: provider.id,
                            configEffort: previousConfigEffort,
                            savedEffort: previousSavedEffort
                        )
                    }
                    _ = try store.updateEffort(for: provider.id, effort: effort)
                    activeProfile.effort = effort
                    try update(activeProfile, for: .codex)
                    codexHasPendingEffortRevert = true
                    codexNeedsRestart = true
                    refresh()
                    message = "推理强度已改为「\(AppTheme.effortLabel(effort))」，重启 ChatGPT 后生效。"
                    return
                }

                _ = try store.updateEffort(for: provider.id, effort: effort)
                activeProfile.effort = effort
                try update(activeProfile, for: client)
                refresh()
                message = "已将 \(client.fullTitle) 推理强度切换为「\(AppTheme.effortLabel(effort))」。"
            } else {
                _ = try store.updateEffort(for: provider.id, effort: effort)
                refresh()
                message = "已预设 \(provider.name) 推理强度为「\(AppTheme.effortLabel(effort))」。"
            }
        } catch {
            refresh()
            problem = error.localizedDescription
        }
    }

    // MARK: - Settings & Multi-Client Confirmation Actions

    func activate(_ target: Provider?, for client: AIClient) {
        guard !busy else { return }
        refresh()

        let isClientRunning = isRunning(for: client)
        let canLaunch = canLaunchOrWake(for: client)

        let prompt = NSAlert()
        if let target {
            let modelLabel = (client == .claude ? (try? target.claudeCodeModel()) : nil) ?? target.model
            prompt.messageText = "将 \(client.fullTitle) 切换到 \(target.name) · \(modelLabel)？"
        } else {
            prompt.messageText = "恢复 \(client.fullTitle) 的原始配置？"
        }

        var details = ""
        if let target {
            let endpoint = (client == .claude ? (try? target.claudeEndpoint()) : nil) ?? target.baseURL
            details += "后续 \(client.fullTitle) 请求和相关项目上下文将发往 \(endpoint)。\n\n"
        }
        switch client {
        case .codex:
            details += "配置写入 \(displayPath(for: .codex))。ChatGPT 桌面端 Codex 模式、Codex CLI 和 IDE 插件默认共用此配置；普通 Chat 不受影响。"
            if isClientRunning {
                details += "\n\nChatGPT 已在运行，应用后将直接唤醒，不会强制重启。"
            }
        case .claude:
            details += "配置写入 \(displayPath(for: .claude))，密钥由本机钥匙串按需提供，不会以明文写入配置文件。\n\n作用于 Claude Code CLI 与 IDE 插件（不影响 Claude 桌面端的对话 / Cowork）；新开会话立即生效。"
            if isClientRunning {
                details += "\n\nClaude Code 已在运行，应用后将直接唤醒对应终端，不会重复启动。"
            }
        }
        prompt.informativeText = details

        let verb = target == nil ? "恢复" : "应用"
        let launchVerb = isClientRunning ? "唤醒" : "启动"
        if canLaunch {
            prompt.addButton(withTitle: "\(verb)并\(launchVerb) \(client.appName)")
            prompt.addButton(withTitle: target == nil ? "仅恢复配置" : "仅更新配置")
        } else {
            prompt.addButton(withTitle: target == nil ? "恢复原始配置" : "立即应用")
        }
        prompt.addButton(withTitle: "取消").keyEquivalent = "\u{1b}"

        NSApp.activate(ignoringOtherApps: true)
        let response = prompt.runModal()
        let openAfter: Bool
        if canLaunch {
            guard response == .alertFirstButtonReturn || response == .alertSecondButtonReturn else { return }
            openAfter = response == .alertFirstButtonReturn
        } else {
            guard response == .alertFirstButtonReturn else { return }
            openAfter = false
        }

        busy = true
        message = nil
        problem = nil
        Task {
            do {
                if let target { _ = try store.key(for: target, input: "") }
                try update(target, for: client)
                var woke: Bool?
                if openAfter {
                    woke = try await launchOrWake(for: client)
                }
                busy = false
                refresh()
                switch client {
                case .codex:
                    if let woke {
                        if woke {
                            codexModelNeedsRestart = true
                            codexEffortBeforeChange = nil
                            codexHasPendingEffortRevert = false
                            codexNeedsRestart = true
                        } else {
                            clearCodexRestartState()
                        }
                        message = woke ? "已更新 ChatGPT · Codex 配置并唤醒 ChatGPT。" : "已更新 ChatGPT · Codex 配置并启动 ChatGPT。"
                    } else {
                        let stillRunning = runningCodexApp() != nil
                        if stillRunning {
                            codexModelNeedsRestart = true
                            codexEffortBeforeChange = nil
                            codexHasPendingEffortRevert = false
                            codexNeedsRestart = true
                        } else {
                            clearCodexRestartState()
                        }
                        message = "已更新 ChatGPT · Codex 配置。"
                    }
                case .claude:
                    if let woke {
                        message = woke ? "已更新 Claude Code 配置并唤醒终端（新会话立即生效）。" : "已更新配置并在终端启动 Claude Code CLI。"
                    } else {
                        message = "已更新 Claude Code 配置，新开终端会话立即生效。"
                    }
                }
            } catch {
                busy = false
                refresh()
                problem = error.localizedDescription
                showFailure(error.localizedDescription)
            }
        }
    }

    func syncBoth(to target: Provider) {
        guard !busy else { return }
        refresh()
        guard target.supportsClaude else {
            problem = "当前服务商不支持 Claude Code（Anthropic API），仅支持 ChatGPT · Codex。"
            return
        }
        let codexIsRunning = runningCodexApp() != nil
        let claudeIsRunning = runningClaudeCLI() != nil
        let canOpenAny = canLaunchOrWake(for: .codex) || canLaunchOrWake(for: .claude)
        let claudeModel = (try? target.claudeCodeModel()) ?? target.model
        let claudeEndpoint = (try? target.claudeEndpoint()) ?? ""

        let prompt = NSAlert()
        prompt.messageText = "同时将 ChatGPT 与 Claude Code 切换到 \(target.name)？"
        var details = "• ChatGPT · Codex → \(target.model)（\(target.baseURL)）\n"
        details += "• Claude · Code → \(claudeModel)（\(claudeEndpoint)）\n"
        details += "• 推理强度：\(AppTheme.effortLabel(target.effort))\n\n"
        details += "密钥均通过本机钥匙串按需提供。若 ChatGPT 或 Claude Code 已在运行，将直接唤醒而不强制重启；Claude Code 仅作用于 CLI 与 IDE 插件，新会话立即生效。"
        prompt.informativeText = details

        if canOpenAny {
            let actionTitle: String
            switch (codexIsRunning, claudeIsRunning) {
            case (true, true):
                actionTitle = "全部应用并唤醒 ChatGPT 与 Claude"
            case (false, false):
                actionTitle = "全部应用并启动 ChatGPT 与 Claude"
            default:
                actionTitle = "全部应用并启动/唤醒 ChatGPT 与 Claude"
            }
            prompt.addButton(withTitle: actionTitle)
            prompt.addButton(withTitle: "仅更新两份配置")
        } else {
            prompt.addButton(withTitle: "全部应用到 ChatGPT 与 Claude")
        }
        prompt.addButton(withTitle: "取消").keyEquivalent = "\u{1b}"

        NSApp.activate(ignoringOtherApps: true)
        let response = prompt.runModal()
        let openAfter: Bool
        if canOpenAny {
            guard response == .alertFirstButtonReturn || response == .alertSecondButtonReturn else { return }
            openAfter = response == .alertFirstButtonReturn
        } else {
            guard response == .alertFirstButtonReturn else { return }
            openAfter = false
        }

        busy = true
        message = nil
        problem = nil
        Task {
            do {
                _ = try store.key(for: target, input: "")
                try update(target, for: .codex)
                try update(target, for: .claude)
                if openAfter {
                    if canLaunchOrWake(for: .codex) {
                        _ = try? await launchOrWake(for: .codex)
                    }
                    if canLaunchOrWake(for: .claude) {
                        _ = try? await launchOrWake(for: .claude)
                    }
                }
                busy = false
                if codexIsRunning {
                    codexModelNeedsRestart = true
                    codexEffortBeforeChange = nil
                    codexHasPendingEffortRevert = false
                    codexNeedsRestart = true
                } else {
                    clearCodexRestartState()
                }
                refresh()
                message = openAfter
                    ? "ChatGPT 与 Claude Code 已全部切换到 \(AppTheme.modelTitle(target.model)) 并已启动/唤醒。"
                    : "ChatGPT 与 Claude Code 已全部切换到 \(AppTheme.modelTitle(target.model))。"
            } catch {
                busy = false
                refresh()
                problem = error.localizedDescription
                showFailure(error.localizedDescription)
            }
        }
    }

    func restoreAll() {
        guard !busy else { return }
        refresh()
        guard codexCanRestore || claudeCanRestore else { return }

        let restoringCodex = codexCanRestore
        let restoringClaude = claudeCanRestore
        let restoringBoth = restoringCodex && restoringClaude
        let codexIsRunning = restoringCodex && runningCodexApp() != nil
        let claudeIsRunning = restoringClaude && runningClaudeCLI() != nil
        let canOpenCodex = restoringCodex && canLaunchOrWake(for: .codex)
        let canOpenClaude = restoringClaude && canLaunchOrWake(for: .claude)
        let canOpenAny = canOpenCodex || canOpenClaude

        let targetSummary: String = {
            if restoringBoth { return "ChatGPT 与 Claude Code" }
            return restoringCodex ? "ChatGPT" : "Claude Code"
        }()

        let prompt = NSAlert()
        prompt.messageText = "全部恢复 \(targetSummary) 的原始配置？"
        var targets: [String] = []
        if restoringCodex { targets.append("ChatGPT · Codex（\(displayPath(for: .codex))）") }
        if restoringClaude { targets.append("Claude · Code（\(displayPath(for: .claude))）") }
        var details = "将恢复以下客户端的原始配置：\n" + targets.map { "• \($0)" }.joined(separator: "\n")
        details += "\n\n不会强制重启正在运行的 ChatGPT 或 Claude Code；Claude Code 恢复后新开会话立即生效。"
        prompt.informativeText = details

        if canOpenAny {
            let shortNames = restoringBoth ? "ChatGPT 与 Claude" : (restoringCodex ? "ChatGPT" : "Claude Code")
            let actionTitle: String
            if restoringBoth {
                switch (codexIsRunning, claudeIsRunning) {
                case (true, true):
                    actionTitle = "全部恢复并唤醒 \(shortNames)"
                case (false, false):
                    actionTitle = "全部恢复并启动 \(shortNames)"
                default:
                    actionTitle = "全部恢复并启动/唤醒 \(shortNames)"
                }
            } else {
                let isRunningTarget = restoringCodex ? codexIsRunning : claudeIsRunning
                actionTitle = isRunningTarget ? "恢复并唤醒 \(shortNames)" : "恢复并启动 \(shortNames)"
            }
            prompt.addButton(withTitle: actionTitle)
            prompt.addButton(withTitle: restoringBoth ? "仅恢复两份配置" : "仅恢复配置")
        } else {
            prompt.addButton(withTitle: "全部恢复 \(targetSummary)")
        }
        prompt.addButton(withTitle: "取消").keyEquivalent = "\u{1b}"

        NSApp.activate(ignoringOtherApps: true)
        let response = prompt.runModal()
        let openAfter: Bool
        if canOpenAny {
            guard response == .alertFirstButtonReturn || response == .alertSecondButtonReturn else { return }
            openAfter = response == .alertFirstButtonReturn
        } else {
            guard response == .alertFirstButtonReturn else { return }
            openAfter = false
        }

        busy = true
        message = nil
        problem = nil
        Task {
            do {
                if restoringCodex {
                    try update(nil, for: .codex)
                }
                if restoringClaude {
                    try update(nil, for: .claude)
                }
                if openAfter {
                    if canOpenCodex {
                        _ = try? await launchOrWake(for: .codex)
                    }
                    if canOpenClaude {
                        _ = try? await launchOrWake(for: .claude)
                    }
                }
                busy = false
                if restoringCodex {
                    if codexIsRunning {
                        codexModelNeedsRestart = true
                        codexEffortBeforeChange = nil
                        codexHasPendingEffortRevert = false
                        codexNeedsRestart = true
                    } else {
                        clearCodexRestartState()
                    }
                }
                refresh()
                message = openAfter
                    ? "已恢复 \(targetSummary) 的原始配置并已启动/唤醒。"
                    : "已恢复 \(targetSummary) 的原始配置。"
            } catch {
                busy = false
                refresh()
                problem = error.localizedDescription
                showFailure(error.localizedDescription)
            }
        }
    }

    // MARK: - Config Writes & Launch / Wake Helpers

    private func update(_ target: Provider?, for client: AIClient) throws {
        switch client {
        case .codex:
            if let target { try store.config.switchTo(target) }
            else { try store.config.restore() }
        case .claude:
            if let target { try store.claude.switchTo(target) }
            else { try store.claude.restore() }
        }
    }

    private func codexApplicationURL() -> URL? {
        runningCodexApp()?.bundleURL ?? AIClient.codex.bundleID.flatMap {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)
        }
    }

    private func runningCodexApp() -> NSRunningApplication? {
        AIClient.codex.bundleID.flatMap {
            NSRunningApplication.runningApplications(withBundleIdentifier: $0)
                .first { !$0.isTerminated }
        }
    }

    private func canLaunchOrWake(for client: AIClient) -> Bool {
        switch client {
        case .codex:
            return codexApplicationURL() != nil
        case .claude:
            return runningClaudeCLI() != nil || terminalApplicationURL() != nil
        }
    }

    /// Launches the client if not running, or wakes it without restarting if already running.
    /// Returns `true` if an already-running instance was woken, `false` if freshly launched.
    private func launchOrWake(for client: AIClient) async throws -> Bool {
        switch client {
        case .codex:
            if let running = runningCodexApp() {
                try await wake(running)
                return true
            }
            guard let url = codexApplicationURL() else {
                throw SwitcherError("未找到 ChatGPT 应用，请确认已安装。")
            }
            try await open(url, for: .codex)
            return false

        case .claude:
            if let running = runningClaudeCLI(), let host = running.hostApp {
                try await wake(host)
                return true
            }
            try await openClaudeCodeCLI()
            return false
        }
    }

    private func terminateRunningApp(_ running: NSRunningApplication, name: String) async throws {
        guard !running.isTerminated else { return }
        guard running.terminate() else {
            throw SwitcherError("\(name) 未退出，请手动退出后重试。")
        }
        for _ in 0..<100 where !running.isTerminated {
            try await Task.sleep(for: .milliseconds(150))
        }
        guard running.isTerminated else {
            throw SwitcherError("请手动退出 \(name) 后重试。")
        }
    }

    private func wake(_ app: NSRunningApplication) async throws {
        app.unhide()
        if let url = app.bundleURL {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            config.createsNewApplicationInstance = false
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
        } else {
            app.activate(options: .activateAllWindows)
        }
    }

    private func open(_ url: URL, for client: AIClient) async throws {
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        switch client {
        case .codex:
            options.environment = ["CODEX_HOME": store.config.home.path]
        case .claude:
            options.environment = ["CLAUDE_CONFIG_DIR": store.claude.home.path]
        }
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: options)
    }

    private func runningClaudeCLI() -> (pid: pid_t, hostApp: NSRunningApplication?)? {
        let estimated = proc_listallpids(nil, 0)
        guard estimated > 0 else { return nil }
        var pids = [pid_t](repeating: 0, count: Int(estimated) + 64)
        let bytes = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard bytes > 0 else { return nil }
        let count = Int(bytes) / MemoryLayout<pid_t>.stride
        let myUID = getuid()
        var fallbackPID: pid_t?

        for pid in pids.prefix(count) where pid > 0 {
            var info = proc_bsdinfo()
            let infoSize = Int32(MemoryLayout<proc_bsdinfo>.stride)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, infoSize) == infoSize,
                  info.pbi_uid == myUID else { continue }

            let comm = withUnsafeBytes(of: info.pbi_comm) { raw -> String in
                let bytes = raw.prefix { $0 != 0 }
                return String(decoding: bytes, as: UTF8.self)
            }
            guard comm == "claude" else { continue }

            var pathBuf = [CChar](repeating: 0, count: 4096)
            let pathLen = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
            if pathLen > 0 {
                let path = String(cString: pathBuf)
                if path.contains(".app/Contents/MacOS/") { continue }
            }

            if let host = ancestorApplication(for: pid) {
                return (pid, host)
            }
            if fallbackPID == nil {
                fallbackPID = pid
            }
        }

        if let pid = fallbackPID {
            let terminalBundleIDs = [
                "com.googlecode.iterm2",
                "com.apple.Terminal",
                "dev.warp.Warp-Stable",
                "com.mitchellh.ghostty",
                "com.github.wez.wezterm"
            ]
            let host = terminalBundleIDs
                .compactMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first { !$0.isTerminated } }
                .first
            return (pid, host)
        }
        return nil
    }

    private func ancestorApplication(for pid: pid_t) -> NSRunningApplication? {
        var current = pid
        var visited = Set<pid_t>()
        while current > 1 && visited.insert(current).inserted {
            var info = proc_bsdinfo()
            let infoSize = Int32(MemoryLayout<proc_bsdinfo>.stride)
            guard proc_pidinfo(current, PROC_PIDTBSDINFO, 0, &info, infoSize) == infoSize else { break }
            let parent = pid_t(info.pbi_ppid)
            guard parent > 1 else { break }
            if let app = NSRunningApplication(processIdentifier: parent),
               !app.isTerminated,
               app.activationPolicy == .regular {
                return app
            }
            current = parent
        }
        return nil
    }

    private func terminalApplicationURL() -> URL? {
        if let runningITerm = NSRunningApplication.runningApplications(withBundleIdentifier: "com.googlecode.iterm2").first?.bundleURL {
            return runningITerm
        }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
    }

    private func openClaudeCodeCLI() async throws {
        guard let terminalURL = terminalApplicationURL() else {
            throw SwitcherError("未找到可用的终端应用（Terminal / iTerm2）。")
        }
        let files = FileManager.default
        let supportDir = store.claude.directory
        try files.createDirectory(at: supportDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let launcherURL = supportDir.appendingPathComponent("launch-claude.command")
        let quotedHome = ClaudeConfigStore.shellQuote(store.claude.home.path)
        let script = """
        #!/bin/zsh -il
        unset ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL ANTHROPIC_MODEL
        export CLAUDE_CONFIG_DIR=\(quotedHome)
        cd "$HOME"
        clear
        if command -v claude >/dev/null 2>&1; then
          exec claude
        else
          echo "未找到 claude 命令，请确认已安装 Claude Code CLI（npm i -g @anthropic-ai/claude-code）。"
          exec zsh -il
        fi
        """
        guard files.createFile(atPath: launcherURL.path, contents: Data(script.utf8), attributes: [.posixPermissions: 0o700]) else {
            throw SwitcherError("无法创建 Claude Code 启动脚本。")
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        _ = try await NSWorkspace.shared.open([launcherURL], withApplicationAt: terminalURL, configuration: config)
    }

    private func showFailure(_ text: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "未完成切换"
        alert.informativeText = text
        alert.runModal()
    }
}
