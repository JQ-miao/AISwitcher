import XCTest
import TOMLKit
@testable import SwitcherKit

final class SwitcherTests: XCTestCase {
    private func fixture() throws -> ConfigStore {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return ConfigStore(home: root, directory: root.appendingPathComponent("data"), authCommand: "/usr/bin/false")
    }

    func testRoundTrip() throws {
        let store = try fixture()
        let config = store.home.appendingPathComponent("config.toml")
        let original = Data("# original\nmodel='native'\n[mcp_servers.docs]\ncommand='docs'\n".utf8)
        try original.write(to: config)
        try store.switchTo(Provider())
        var second = Provider()
        second.model = "deepseek-v4-pro"
        try store.switchTo(second)
        XCTAssertEqual(try store.activeID(), second.id)
        try store.restore()
        XCTAssertEqual(try Data(contentsOf: config), original)
    }

    func testNewConfigurationAndExternalEdit() throws {
        let store = try fixture()
        let config = store.home.appendingPathComponent("config.toml")
        try store.switchTo(Provider())
        try store.restore()
        XCTAssertFalse(FileManager.default.fileExists(atPath: config.path))
        try store.switchTo(Provider())
        var live = try Data(contentsOf: config)
        live.append(Data("\n[features]\nexample = true\n".utf8))
        try live.write(to: config)
        try store.restore()
        let restored = try String(contentsOf: config, encoding: .utf8)
        XCTAssertTrue(restored.contains("example"))
        XCTAssertFalse(restored.contains("ai_switcher"))
    }

    func testCredentialIsolation() throws {
        let store = ProfileStore(config: try fixture())
        let profile = Provider()
        try store.config.switchTo(profile)
        var other = profile
        other.baseURL = "https://example.com/v1"
        XCTAssertThrowsError(try store.config.activeProfile(in: [other]))
        try JSONEncoder().encode([profile]).write(to: store.config.directory.appendingPathComponent("providers.json"))
        XCTAssertThrowsError(try store.key(for: other, input: ""))
        XCTAssertThrowsError(try store.key(for: profile, input: "one\ntwo"))
        XCTAssertThrowsError(try store.supplyCodexCredential(id: profile.id))
        XCTAssertThrowsError(try store.delete(profile.id))
    }

    func testRefusesToOverwriteUnknownConfig() throws {
        let store = try fixture()
        let config = store.home.appendingPathComponent("config.toml")
        for contents in ["[invalid", "[model_providers.ai_switcher]\nname='existing'", "model_providers = 123"] {
            let original = Data(contents.utf8)
            try original.write(to: config)
            XCTAssertThrowsError(try store.switchTo(Provider()))
            XCTAssertEqual(try Data(contentsOf: config), original)
        }
        try FileManager.default.removeItem(at: config)
        try FileManager.default.createSymbolicLink(at: config, withDestinationURL: store.home.appendingPathComponent("other.toml"))
        XCTAssertThrowsError(try store.switchTo(Provider()))
    }

    private func bundledCodex(in store: ConfigStore) throws -> Process {
        let cli = "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex"
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: cli))
        let process = Process()
        process.executableURL = URL(fileURLWithPath: cli)
        process.currentDirectoryURL = store.home
        process.environment = ["HOME": store.home.path, "CODEX_HOME": store.home.path, "PATH": "/usr/bin:/bin"]
        return process
    }

    func testBundledCodexAcceptsConfiguration() throws {
        let store = try fixture()
        try store.switchTo(Provider())
        let process = try bundledCodex(in: store)
        process.arguments = ["app-server", "--print-startup-config", "--strict-config"]
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
    }

    func testBundledCodexListsModel() async throws {
        let store = try fixture()
        let profile = Provider()
        try store.switchTo(profile)
        let process = try bundledCodex(in: store)
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.arguments = ["app-server", "--strict-config", "-c", "cli_auth_credentials_store=\"file\"", "-c", "analytics.enabled=false"]
        try process.run()
        defer {
            try? input.fileHandleForWriting.close()
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 10) {
            if process.isRunning { process.terminate() }
        }
        func send(_ message: [String: Any]) throws {
            var data = try JSONSerialization.data(withJSONObject: message)
            data.append(10)
            try input.fileHandleForWriting.write(contentsOf: data)
        }
        try send(["method": "initialize", "id": 1, "params": ["clientInfo": ["name": "switcher_test", "version": "1.0"]]])
        for try await line in output.fileHandleForReading.bytes.lines {
            let message = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
            guard let id = message?["id"] as? Int else { continue }
            let result = try XCTUnwrap(message?["result"] as? [String: Any])
            if id == 1 {
                try send(["method": "initialized"])
                try send(["id": 2, "method": "model/list", "params": [String: String]()])
            } else if id == 2 {
                let models = try XCTUnwrap(result["data"] as? [[String: Any]])
                XCTAssertTrue(models.contains { $0["model"] as? String == profile.model })
                return
            }
        }
        XCTFail("Codex did not return a model list")
    }

    func testAPI() throws {
        var profile = Provider()
        profile.baseURL = "https://gateway.example/v1/"
        let request = try ProviderAPI.request(for: profile, key: "sample", testing: true)
        XCTAssertEqual(request.url?.absoluteString, "https://gateway.example/v1/responses")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertFalse(String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self).contains("sample"))
        let list = Data(#"{"data":[{"id":"b"},{"id":"a"},{"id":"b"}]}"#.utf8)
        XCTAssertEqual(try ProviderAPI.modelIDs(list), ["a", "b"])
        XCTAssertTrue(try ProviderAPI.isFinished(#"data: {"type":"response.completed"}"#))
        XCTAssertThrowsError(try ProviderAPI.isFinished(#"data: {"type":"response.failed"}"#))
        for address in ["http://example.org", "https://u:p@example.org", "https://example.org/?key=x", "https://example.org/responses"] {
            profile.baseURL = address
            XCTAssertThrowsError(try profile.validated())
        }
    }

    func testProviderConfig() throws {
        let original = try CodexConfig.parse("[mcp_servers.docs]\ncommand='docs'\n[model_providers.other]\nname='Existing'")
        try CodexConfig.apply(Provider(), to: original, authCommand: "/Apps/AI Switcher")
        let text = original.convert(to: .toml)
        let result = try CodexConfig.parse(text)
        let providers = result["model_providers"]?.table
        XCTAssertEqual(result["mcp_servers"]?.table?["docs"]?.table?["command"]?.string, "docs")
        XCTAssertEqual(providers?["other"]?.table?["name"]?.string, "Existing")
        XCTAssertEqual(providers?["ai_switcher"]?.table?["wire_api"]?.string, "responses")
        XCTAssertEqual(providers?["ai_switcher"]?.table?["auth"]?.table?["command"]?.string, "/Apps/AI Switcher")
        XCTAssertFalse(text.contains("bearer_token"))
    }

    private func claudeFixture(authCommand: String = "/Applications/AI Switcher.app/Contents/MacOS/AISwitcher") throws -> ClaudeConfigStore {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let home = root.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return ClaudeConfigStore(home: home, directory: root.appendingPathComponent("data"), authCommand: authCommand)
    }

    func testClaudeRoundTrip() throws {
        let store = try claudeFixture()
        let original = Data("""
        {
          "permissions": { "allow": ["Bash(git status)"] },
          "enabledPlugins": { "example": true },
          "model": "claude-sonnet-4-6",
          "env": {
            "CUSTOM_FLAG": "keep-me",
            "ANTHROPIC_API_KEY": "sk-ant-original"
          }
        }
        """.utf8)
        try original.write(to: store.settingsURL)

        let flash = Provider()
        try store.switchTo(flash)
        let switchedJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: store.settingsURL)) as? [String: Any])
        XCTAssertEqual(switchedJSON["apiKeyHelper"] as? String,
                       "exec '/Applications/AI Switcher.app/Contents/MacOS/AISwitcher' --claude-auth \(flash.id.uuidString)")
        XCTAssertEqual(switchedJSON["model"] as? String, "deepseek-flash[1m]")
        XCTAssertEqual(switchedJSON["effortLevel"] as? String, "high")
        let switchedEnv = try XCTUnwrap(switchedJSON["env"] as? [String: Any])
        XCTAssertEqual(switchedEnv["ANTHROPIC_BASE_URL"] as? String, "https://api.deepseek.com/anthropic")
        XCTAssertEqual(switchedEnv["ANTHROPIC_MODEL"] as? String, "deepseek-flash[1m]")
        XCTAssertEqual(switchedEnv["ANTHROPIC_DEFAULT_OPUS_MODEL"] as? String, "deepseek-v4-pro")
        XCTAssertEqual(switchedEnv["ANTHROPIC_DEFAULT_SONNET_MODEL"] as? String, "deepseek-flash[1m]")
        XCTAssertEqual(switchedEnv["CUSTOM_FLAG"] as? String, "keep-me")
        XCTAssertNil(switchedEnv["ANTHROPIC_API_KEY"])
        XCTAssertNotNil(switchedJSON["permissions"])

        let activeFlash = try XCTUnwrap(store.activeProfile(in: [flash]))
        XCTAssertEqual(activeFlash.id, flash.id)
        XCTAssertEqual(activeFlash.model, "deepseek-flash")
        XCTAssertEqual(activeFlash.effort, "high")

        var pro = Provider()
        pro.model = "deepseek-v4-pro"
        pro.effort = "max"
        try store.switchTo(pro)
        XCTAssertEqual(try store.activeID(), pro.id)
        let activePro = try XCTUnwrap(store.activeProfile(in: [flash, pro]))
        XCTAssertEqual(activePro.model, "deepseek-v4-pro")
        XCTAssertEqual(activePro.effort, "max")

        try store.restore()
        XCTAssertEqual(try Data(contentsOf: store.settingsURL), original)
        XCTAssertNil(try store.activeID())
    }

    func testClaudeNewConfigAndExternalEdit() throws {
        let store = try claudeFixture()
        try store.switchTo(Provider())
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.settingsURL.path))
        try store.restore()
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.settingsURL.path))

        try store.switchTo(Provider())
        var live = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: store.settingsURL)) as? [String: Any])
        live["enabledPlugins"] = ["custom-plugin": true]
        var env = (live["env"] as? [String: Any]) ?? [:]
        env["USER_ADDED"] = "yes"
        live["env"] = env
        try JSONSerialization.data(withJSONObject: live, options: [.prettyPrinted]).write(to: store.settingsURL)

        try store.restore()
        let restored = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: store.settingsURL)) as? [String: Any])
        XCTAssertNil(restored["apiKeyHelper"])
        XCTAssertNil(restored["model"])
        XCTAssertNotNil(restored["enabledPlugins"])
        let restoredEnv = try XCTUnwrap(restored["env"] as? [String: Any])
        XCTAssertEqual(restoredEnv["USER_ADDED"] as? String, "yes")
        XCTAssertNil(restoredEnv["ANTHROPIC_BASE_URL"])
    }

    func testClaudeRefusesInvalidOrUnknownConfig() throws {
        let store = try claudeFixture()
        for contents in ["{invalid", "[]", #"{"env": 123}"#, #"{"apiKeyHelper": "exec '/x' --claude-auth bad"}"#] {
            let original = Data(contents.utf8)
            try original.write(to: store.settingsURL)
            XCTAssertThrowsError(try store.switchTo(Provider()))
            XCTAssertEqual(try Data(contentsOf: store.settingsURL), original)
        }
        try FileManager.default.removeItem(at: store.settingsURL)
        try FileManager.default.createSymbolicLink(at: store.settingsURL,
                                                   withDestinationURL: store.home.appendingPathComponent("other.json"))
        XCTAssertThrowsError(try store.switchTo(Provider()))

        let clean = try claudeFixture()
        var custom = Provider()
        custom.baseURL = "https://example.com/v1"
        XCTAssertThrowsError(try clean.switchTo(custom))
    }

    func testClaudeIsolationAndDualClientIndependence() throws {
        let codex = try fixture()
        let claude = try claudeFixture()
        let store = ProfileStore(config: codex, claude: claude)

        let deepSeekA = Provider()
        var deepSeekB = Provider()
        deepSeekB.model = "deepseek-v4-pro"

        try store.config.switchTo(deepSeekA)
        try store.claude.switchTo(deepSeekB)

        XCTAssertEqual(try store.config.activeID(), deepSeekA.id)
        XCTAssertEqual(try store.claude.activeID(), deepSeekB.id)
        XCTAssertThrowsError(try store.delete(deepSeekA.id))
        XCTAssertThrowsError(try store.delete(deepSeekB.id))
        XCTAssertThrowsError(try store.supplyClaudeCredential(id: deepSeekB.id))

        try store.config.restore()
        XCTAssertNil(try store.config.activeID())
        XCTAssertEqual(try store.claude.activeID(), deepSeekB.id)

        try store.claude.restore()
        XCTAssertNil(try store.claude.activeID())
    }

    func testClaudeAPI() throws {
        var profile = Provider()
        profile.baseURL = "https://api.deepseek.com/"
        let request = try ProviderAPI.claudeRequest(for: profile, key: "sk-sample")
        XCTAssertEqual(request.url?.absoluteString, "https://api.deepseek.com/anthropic/v1/messages")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "sk-sample")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2023-06-01")
        XCTAssertFalse(String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self).contains("sk-sample"))

        try ProviderAPI.validateClaudeResponse(Data(#"{"id":"msg_1","type":"message","content":[{"type":"text","text":"OK"}]}"#.utf8))
        XCTAssertThrowsError(try ProviderAPI.validateClaudeResponse(Data(#"{"type":"error","error":{"message":"bad"}}"#.utf8)))

        profile.baseURL = "https://other.example/v1"
        XCTAssertThrowsError(try ProviderAPI.claudeRequest(for: profile, key: "sk-sample"))
    }

    func testValidateAndUpdateKeyGuards() throws {
        let store = ProfileStore(config: try fixture())
        XCTAssertEqual(try store.validateKey("  sk-test-123\n "), "sk-test-123")
        XCTAssertThrowsError(try store.validateKey("   "))
        XCTAssertThrowsError(try store.validateKey("sk-has space"))
        XCTAssertThrowsError(try store.validateKey("sk-中文"))
        XCTAssertThrowsError(try store.updateKey(for: UUID(), input: "sk-test-123"))
        XCTAssertThrowsError(try store.storedKey(for: UUID()))
    }

    func testUpdateEffortPersistsAndValidates() throws {
        let codex = try fixture()
        let claude = try claudeFixture()
        let store = ProfileStore(config: codex, claude: claude)
        let profile = Provider()
        try FileManager.default.createDirectory(at: codex.directory, withIntermediateDirectories: true)
        try JSONEncoder().encode([profile]).write(to: codex.directory.appendingPathComponent("providers.json"))

        try store.config.switchTo(profile)
        try store.claude.switchTo(profile)

        let updated = try store.updateEffort(for: profile.id, effort: "max")
        XCTAssertEqual(updated.effort, "max")
        XCTAssertEqual(try store.load().first?.effort, "max")

        // Updating persisted default does not break or overwrite active client configs until applied
        XCTAssertEqual(try store.config.activeProfile(in: try store.load())?.effort, "high")
        XCTAssertEqual(try store.claude.activeProfile(in: try store.load())?.effort, "high")

        // Applying new effort to Codex only leaves Claude independent
        var codexMax = try XCTUnwrap(store.config.activeProfile(in: try store.load()))
        codexMax.effort = "max"
        try store.config.switchTo(codexMax)
        XCTAssertEqual(try store.config.activeProfile(in: try store.load())?.effort, "max")
        XCTAssertEqual(try store.claude.activeProfile(in: try store.load())?.effort, "high")

        // Rejects unsupported effort and unknown provider ID
        XCTAssertThrowsError(try store.updateEffort(for: profile.id, effort: "medium"))
        XCTAssertThrowsError(try store.updateEffort(for: UUID(), effort: "low"))
    }

    func testFirstTierPresetsEndpointsAndRequests() throws {
        let cases: [(ProviderPreset, String, String, String)] = [
            (.deepseek, "https://api.deepseek.com", "https://api.deepseek.com/responses", "https://api.deepseek.com/anthropic/v1/messages"),
            (.kimi, "https://api.moonshot.cn/v1", "https://api.moonshot.cn/v1/responses", "https://api.moonshot.cn/anthropic/v1/messages"),
            (.kimi, "https://api.moonshot.ai/v1", "https://api.moonshot.ai/v1/responses", "https://api.moonshot.ai/anthropic/v1/messages"),
            (.kimi, "https://api.kimi.com/coding/v1", "https://api.kimi.com/coding/v1/responses", "https://api.kimi.com/coding/v1/messages"),
            (.kimi, "https://api.kimi.ai/coding/v1", "https://api.kimi.ai/coding/v1/responses", "https://api.kimi.ai/coding/v1/messages"),
            (.qwen, "https://dashscope.aliyuncs.com/compatible-mode/v1", "https://dashscope.aliyuncs.com/compatible-mode/v1/responses", "https://dashscope.aliyuncs.com/apps/anthropic/v1/messages"),
            (.qwen, "https://coding.dashscope.aliyuncs.com/v1", "https://coding.dashscope.aliyuncs.com/v1/responses", "https://coding.dashscope.aliyuncs.com/apps/anthropic/v1/messages"),
            (.qwen, "https://dashscope-intl.aliyuncs.com/compatible-mode/v1", "https://dashscope-intl.aliyuncs.com/compatible-mode/v1/responses", "https://dashscope-intl.aliyuncs.com/apps/anthropic/v1/messages"),
            (.qwen, "https://ws123.cn-beijing.maas.aliyuncs.com/compatible-mode/v1", "https://ws123.cn-beijing.maas.aliyuncs.com/compatible-mode/v1/responses", "https://ws123.cn-beijing.maas.aliyuncs.com/apps/anthropic/v1/messages"),
            (.zhipu, "https://open.bigmodel.cn/api/v1", "https://open.bigmodel.cn/api/v1/responses", "https://open.bigmodel.cn/api/anthropic/v1/messages"),
            (.zhipu, "https://api.z.ai/api/v1", "https://api.z.ai/api/v1/responses", "https://api.z.ai/api/anthropic/v1/messages"),
            (.volcengine, "https://ark.cn-beijing.volces.com/api/v3", "https://ark.cn-beijing.volces.com/api/v3/responses", "https://ark.cn-beijing.volces.com/api/compatible/v1/messages"),
            (.volcengine, "https://ark.cn-beijing.volces.com/api/coding/v3", "https://ark.cn-beijing.volces.com/api/coding/v3/responses", "https://ark.cn-beijing.volces.com/api/coding/v1/messages")
        ]

        for (preset, baseURL, expectedResponses, expectedClaude) in cases {
            var provider = Provider.preset(preset)
            provider.baseURL = baseURL
            XCTAssertEqual(provider.preset, preset, "Preset mismatch for \(baseURL)")
            XCTAssertTrue(provider.supportsClaude, "Expected Claude support for \(baseURL)")

            let codexReq = try ProviderAPI.request(for: provider, key: "sk-test", testing: true)
            XCTAssertEqual(codexReq.url?.absoluteString, expectedResponses)

            let claudeReq = try ProviderAPI.claudeRequest(for: provider, key: "sk-test")
            XCTAssertEqual(claudeReq.url?.absoluteString, expectedClaude)

            XCTAssertTrue(Provider.isSupportedClaudeEndpoint(try provider.claudeEndpoint()))
        }

        // Reject lookalike / spoofed domains
        for badURL in [
            "https://evil-api.moonshot.cn/v1",
            "https://evil.dashscope.aliyuncs.com/compatible-mode/v1",
            "https://fake.open.bigmodel.cn/api/v1",
            "https://ark.a.b.volces.com/api/v3",
            "https://dashscope.aliyuncs.com/v1"
        ] {
            var spoof = Provider()
            spoof.name = "Spoof"
            spoof.baseURL = badURL
            spoof.model = "test-model"
            XCTAssertFalse(spoof.supportsClaude, "Should not trust \(badURL)")
            XCTAssertThrowsError(try spoof.claudeEndpoint())
        }

        for badClaudeEndpoint in [
            "https://evil.example/anthropic",
            "http://api.moonshot.cn/anthropic",
            "https://api.moonshot.cn/v1",
            "https://dashscope.aliyuncs.com/anthropic",
            "https://ark.cn-beijing.volces.com/api/v3"
        ] {
            XCTAssertFalse(Provider.isSupportedClaudeEndpoint(badClaudeEndpoint), "Should reject \(badClaudeEndpoint)")
        }
    }

    func testFirstTierPresetsClaudeAndCodexRoundTrip() throws {
        let codex = try fixture()
        let claude = try claudeFixture()

        // Kimi standard (distinct opus/haiku role mapping)
        let kimi = Provider.preset(.kimi)
        try codex.switchTo(kimi)
        try claude.switchTo(kimi)
        XCTAssertEqual(try codex.activeProfile(in: [kimi])?.model, "kimi-k3.1-pro")
        XCTAssertEqual(try claude.activeProfile(in: [kimi])?.model, "kimi-k3.1-pro")
        let kimiJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: claude.settingsURL)) as? [String: Any])
        let kimiEnv = try XCTUnwrap(kimiJSON["env"] as? [String: Any])
        XCTAssertEqual(kimiEnv["ANTHROPIC_BASE_URL"] as? String, "https://api.moonshot.cn/anthropic")
        XCTAssertEqual(kimiEnv["ANTHROPIC_DEFAULT_OPUS_MODEL"] as? String, "kimi-k3.1-pro")
        XCTAssertEqual(kimiEnv["ANTHROPIC_DEFAULT_HAIKU_MODEL"] as? String, "kimi-k3.1-pro-highspeed")

        // Qwen Coding Plan (all roles stay pinned to selected model)
        var qwenCoding = Provider.preset(.qwen)
        qwenCoding.baseURL = "https://coding.dashscope.aliyuncs.com/v1"
        qwenCoding.model = "qwen3.7-plus"
        try claude.switchTo(qwenCoding)
        let qwenJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: claude.settingsURL)) as? [String: Any])
        let qwenEnv = try XCTUnwrap(qwenJSON["env"] as? [String: Any])
        XCTAssertEqual(qwenEnv["ANTHROPIC_BASE_URL"] as? String, "https://coding.dashscope.aliyuncs.com/apps/anthropic")
        XCTAssertEqual(qwenEnv["ANTHROPIC_DEFAULT_OPUS_MODEL"] as? String, "qwen3.7-plus")
        XCTAssertEqual(qwenEnv["ANTHROPIC_DEFAULT_HAIKU_MODEL"] as? String, "qwen3.7-plus")

        // Zhipu GLM
        let zhipu = Provider.preset(.zhipu)
        try claude.switchTo(zhipu)
        let zhipuJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: claude.settingsURL)) as? [String: Any])
        let zhipuEnv = try XCTUnwrap(zhipuJSON["env"] as? [String: Any])
        XCTAssertEqual(zhipuEnv["ANTHROPIC_BASE_URL"] as? String, "https://open.bigmodel.cn/api/anthropic")
        XCTAssertEqual(zhipuEnv["ANTHROPIC_DEFAULT_OPUS_MODEL"] as? String, "glm-5.4")
        XCTAssertEqual(zhipuEnv["ANTHROPIC_DEFAULT_HAIKU_MODEL"] as? String, "glm-5.3-flash")

        // Volcengine Ark with custom Endpoint ID
        var volc = Provider.preset(.volcengine)
        volc.model = "ep-20261225-custom"
        try codex.switchTo(volc)
        try claude.switchTo(volc)
        let volcJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: claude.settingsURL)) as? [String: Any])
        let volcEnv = try XCTUnwrap(volcJSON["env"] as? [String: Any])
        XCTAssertEqual(volcEnv["ANTHROPIC_BASE_URL"] as? String, "https://ark.cn-beijing.volces.com/api/compatible")
        XCTAssertEqual(volcEnv["ANTHROPIC_MODEL"] as? String, "ep-20261225-custom")
        XCTAssertEqual(volcEnv["ANTHROPIC_DEFAULT_OPUS_MODEL"] as? String, "ep-20261225-custom")
        XCTAssertEqual(volcEnv["ANTHROPIC_DEFAULT_HAIKU_MODEL"] as? String, "ep-20261225-custom")
        XCTAssertEqual(try claude.activeProfile(in: [volc])?.model, "ep-20261225-custom")

        // Verify Codex catalog for Volcengine Ark
        let catalogData = try Data(contentsOf: codex.directory.appendingPathComponent("\(volc.id).json"))
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: catalogData) as? [String: Any])
        let models = try XCTUnwrap(catalog["models"] as? [[String: Any]])
        XCTAssertEqual(models.first?["context_window"] as? Int, 262_144)
        XCTAssertEqual(models.first?["supports_parallel_tool_calls"] as? Bool, true)
        XCTAssertEqual(models.first?["input_modalities"] as? [String], ["text", "image"])

        try codex.restore()
        try claude.restore()
        XCTAssertNil(try codex.activeID())
        XCTAssertNil(try claude.activeID())
    }
}