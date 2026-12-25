# AI Switcher

macOS 14+ 菜单栏工具，可独立或同步将 **ChatGPT · Codex** 与 **Claude · Code** 的 AI 核心切换到 **DeepSeek、Kimi（月之暗面）、通义千问（阿里云百炼）、智谱 GLM（BigModel）、火山方舟（豆包）**（或将 Codex 切换到任意自定义 Responses API 服务商），并随时一键恢复原始配置。

- **ChatGPT · Codex**：读写 `$CODEX_HOME/config.toml`（默认 `~/.codex/config.toml`），通过 OpenAI Responses API 接入，作用于新版 ChatGPT 桌面端 Codex 模式、Codex CLI 和 IDE 插件，不影响普通 Chat。
- **Claude · Code**：读写 `$CLAUDE_CONFIG_DIR/settings.json`（默认 `~/.claude/settings.json`），自动映射各内置服务商的官方 Anthropic Messages 兼容端点，作用于 **Claude Code CLI** 与 IDE 插件（不影响 Claude 桌面端的对话 / Cowork），切换后可直接唤起终端启动 `claude`。

### 内置双端服务商（ChatGPT · Codex + Claude · Code）

| 服务商 | Codex (Responses API) | Claude Code (Anthropic API) | 快捷模型 / 说明 |
| :--- | :--- | :--- | :--- |
| **DeepSeek** | `https://api.deepseek.com` | `https://api.deepseek.com/anthropic` | `deepseek-flash`（Claude 自动使用 `deepseek-flash[1m]`）、`deepseek-v4-pro` |
| **Kimi · 月之暗面** | `https://api.moonshot.cn/v1`（另支持 `.ai` 与 `api.kimi.com/coding/v1`） | `https://api.moonshot.cn/anthropic`（Coding 套餐自动映射 `/coding`） | `kimi-k3.1-pro`、`kimi-k3.1-pro-highspeed` / `k3.2-flash`，支持自定义模型 ID |
| **通义千问 · 阿里云百炼** | `https://dashscope.aliyuncs.com/compatible-mode/v1`（支持国际版、Coding Plan 与 Workspace 域名） | `https://dashscope.aliyuncs.com/apps/anthropic`（按所选端点自动匹配） | `qwen3.7-plus`、`qwen4-max` / `qwen3.6-plus`，支持自定义模型 ID |
| **智谱 GLM · BigModel** | `https://open.bigmodel.cn/api/v1`（另支持 `api.z.ai/api/v1`） | `https://open.bigmodel.cn/api/anthropic` | `glm-5.4`、`glm-5.3-flash`，支持自定义模型 ID |
| **火山方舟 · 豆包** | `https://ark.cn-beijing.volces.com/api/v3`（另支持 Coding Plan `/api/coding/v3`） | `https://ark.cn-beijing.volces.com/api/compatible`（Coding 套餐自动映射 `/api/coding`） | `doubao-seed-code`、`doubao-seed-2.0-code`，支持填写方舟推理接入点 ID（`ep-...`） |

## 下载与安装

前往 [GitHub Releases](https://github.com/JQ-miao/AISwitcher/releases) 下载最新版本的 `AI-Switcher-v*-universal.zip`（同时支持 Apple Silicon 与 Intel Mac，已使用 Apple Developer ID 正式签名并通过 Apple 官方公证），解压后将 `AI Switcher.app` 拖入「应用程序」文件夹即可直接打开使用。

## 使用

1. 打开 `AI Switcher.app`，点击菜单栏中的左右箭头图标。
2. 在弹窗顶部可直观查看 **ChatGPT · Codex** 与 **Claude · Code** 的当前状态，点击卡片即可切换要操作的客户端。
3. 点击「管理服务商」并选择内置服务商（DeepSeek / Kimi / 通义千问 / 智谱 GLM / 火山方舟）或自定义服务商，按需切换区域/套餐端点并输入 API Key（仅存入本机钥匙串，不写进明文配置文件）。
4. 点击「同时测试 ChatGPT 与 Claude 接口」可分别验证 Responses API 与 Anthropic API 连通性（发送极短请求，可能产生少量费用）。
5. 保存后可选择：
   - 单独切到 **ChatGPT · Codex** 或 **Claude · Code**；
   - 点击「全部切换」或在菜单栏点击「同步到 ChatGPT / Claude」一键双端同步；
   - 随时在菜单栏切换模型与推理强度，或恢复单个 / 全部客户端的原始配置。

切到第三方后，后续 Codex / Claude Code 请求可能包含代码和项目上下文，由所选服务商处理并计费。本工具不迁移或删除历史会话，也不操作 ChatGPT / Claude 登录凭据。

## 数据与恢复

- **ChatGPT · Codex**：读写 `$CODEX_HOME/config.toml`（默认 `~/.codex/config.toml`），备份保存在 `~/Library/Application Support/AI Switcher/original.json`。
- **Claude · Code**：读写 `$CLAUDE_CONFIG_DIR/settings.json`（默认 `~/.claude/settings.json`），备份保存在 `~/Library/Application Support/AI Switcher/claude-original.json`。
- 两份配置彼此独立备份与恢复。切换时完整保留原有 MCP、插件、权限及其他自定义环境变量；恢复时若无外部新增改动则逐字节还原原文件，若有新增设置则智能合并保留；若原先不存在配置文件且无新增设置，恢复时自动清理。
- 新输入的 API Key 加密存入 macOS 钥匙串，不写入配置文件。应用内认证助手分别通过 macOS 代码签名校验 OpenAI Codex（`--codex-auth`）与 Anthropic Claude（`--claude-auth`）客户端身份后才按需提供密钥。
- **移动、重新打包或删除应用前请先恢复所有客户端的原始配置**，因为配置文件引用了应用内认证助手的绝对路径。正在被任一客户端使用的服务商需先恢复原始配置再编辑或删除。
- GitHub Releases 提供的发行包已通过 Apple Developer ID 签名与公证；若自行从源码本地执行 `make app` 构建，默认为 ad-hoc 签名，重新编译后 macOS 可能要求重新授权钥匙串访问。

## 构建与测试

在本目录使用 Xcode 或支持 Swift 5.10+ 的 Apple 工具链运行：

- `make test`：运行单元测试（配置测试全部使用临时目录；若找不到 ChatGPT 自带的 Codex CLI，对应的集成测试会跳过）。
- `make app`：构建当前 Mac 架构的 `AI Switcher.app`（首次构建需要下载 `TOMLKit`）。
- `make release NOTARY_PROFILE=<keychain-profile>`：使用本机 `Developer ID Application` 证书构建 Universal 通用架构并提交 Apple 公证、钉入票据，在 `dist/` 下输出可发布的 `.zip` 包。

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。

