import AppKit
import SwiftUI
import SwitcherKit

enum AppTheme {
    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    // MARK: - Surfaces & Borders

    static let popoverTint = dynamic(
        light: NSColor(srgbRed: 0.965, green: 0.968, blue: 0.976, alpha: 0.90),
        dark: NSColor(srgbRed: 0.110, green: 0.115, blue: 0.128, alpha: 0.90)
    )
    static let settingsCanvas = dynamic(
        light: NSColor(srgbRed: 0.955, green: 0.958, blue: 0.966, alpha: 1),
        dark: NSColor(srgbRed: 0.105, green: 0.110, blue: 0.122, alpha: 1)
    )
    static let sidebarBackdrop = dynamic(
        light: NSColor(srgbRed: 0.930, green: 0.934, blue: 0.945, alpha: 1),
        dark: NSColor(srgbRed: 0.130, green: 0.135, blue: 0.148, alpha: 1)
    )
    static let surfacePrimary = dynamic(
        light: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
        dark: NSColor(srgbRed: 0.155, green: 0.162, blue: 0.180, alpha: 1)
    )
    static let surfaceSecondary = dynamic(
        light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.055),
        dark: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.075)
    )
    static let segmentedTrack = dynamic(
        light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.065),
        dark: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.34)
    )
    static let segmentedActivePill = dynamic(
        light: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
        dark: NSColor(srgbRed: 0.205, green: 0.214, blue: 0.236, alpha: 1)
    )
    static let surfaceHover = dynamic(
        light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.038),
        dark: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.06)
    )
    static let hairline = dynamic(
        light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.085),
        dark: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.10)
    )
    static let hairlineStrong = dynamic(
        light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.13),
        dark: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.15)
    )
    static let cardShadow = dynamic(
        light: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.055),
        dark: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.28)
    )

    // MARK: - Typography (Achromatic High Contrast)

    static let textPrimary = dynamic(
        light: NSColor(srgbRed: 0.08, green: 0.085, blue: 0.10, alpha: 1),
        dark: NSColor(srgbRed: 0.95, green: 0.955, blue: 0.968, alpha: 1)
    )
    static let textSecondary = dynamic(
        light: NSColor(srgbRed: 0.32, green: 0.34, blue: 0.38, alpha: 1),
        dark: NSColor(srgbRed: 0.64, green: 0.66, blue: 0.71, alpha: 1)
    )
    static let textTertiary = dynamic(
        light: NSColor(srgbRed: 0.43, green: 0.45, blue: 0.50, alpha: 1),
        dark: NSColor(srgbRed: 0.49, green: 0.51, blue: 0.57, alpha: 1)
    )

    // MARK: - Client Accents

    // Codex (Deep Jade / Seafoam)
    static let codexAccentFill = dynamic(
        light: NSColor(srgbRed: 0.06, green: 0.46, blue: 0.43, alpha: 1),
        dark: NSColor(srgbRed: 0.075, green: 0.53, blue: 0.49, alpha: 1)
    )
    static let codexAccentText = dynamic(
        light: NSColor(srgbRed: 0.043, green: 0.376, blue: 0.349, alpha: 1),
        dark: NSColor(srgbRed: 0.31, green: 0.82, blue: 0.77, alpha: 1)
    )
    static let codexSoftSurface = dynamic(
        light: NSColor(srgbRed: 0.06, green: 0.46, blue: 0.43, alpha: 0.08),
        dark: NSColor(srgbRed: 0.31, green: 0.82, blue: 0.77, alpha: 0.13)
    )
    static let codexBorder = dynamic(
        light: NSColor(srgbRed: 0.06, green: 0.46, blue: 0.43, alpha: 0.28),
        dark: NSColor(srgbRed: 0.31, green: 0.82, blue: 0.77, alpha: 0.30)
    )

    // Claude (Refined Burnt Sienna / Warm Apricot)
    static let claudeAccentFill = dynamic(
        light: NSColor(srgbRed: 0.75, green: 0.30, blue: 0.14, alpha: 1),
        dark: NSColor(srgbRed: 0.79, green: 0.35, blue: 0.19, alpha: 1)
    )
    static let claudeAccentText = dynamic(
        light: NSColor(srgbRed: 0.62, green: 0.235, blue: 0.095, alpha: 1),
        dark: NSColor(srgbRed: 0.95, green: 0.61, blue: 0.45, alpha: 1)
    )
    static let claudeSoftSurface = dynamic(
        light: NSColor(srgbRed: 0.75, green: 0.30, blue: 0.14, alpha: 0.075),
        dark: NSColor(srgbRed: 0.95, green: 0.61, blue: 0.45, alpha: 0.13)
    )
    static let claudeBorder = dynamic(
        light: NSColor(srgbRed: 0.75, green: 0.30, blue: 0.14, alpha: 0.28),
        dark: NSColor(srgbRed: 0.95, green: 0.61, blue: 0.45, alpha: 0.30)
    )

    // MARK: - Provider Brand Accents

    // DeepSeek brand blue
    static let deepseekBrand = dynamic(
        light: NSColor(srgbRed: 0.23, green: 0.39, blue: 0.90, alpha: 1),
        dark: NSColor(srgbRed: 0.45, green: 0.62, blue: 1.0, alpha: 1)
    )
    static let deepseekFill = dynamic(
        light: NSColor(srgbRed: 0.25, green: 0.42, blue: 0.92, alpha: 1),
        dark: NSColor(srgbRed: 0.28, green: 0.45, blue: 0.94, alpha: 1)
    )

    // Kimi / Moonshot midnight indigo
    static let kimiBrand = dynamic(
        light: NSColor(srgbRed: 0.16, green: 0.21, blue: 0.34, alpha: 1),
        dark: NSColor(srgbRed: 0.74, green: 0.81, blue: 0.96, alpha: 1)
    )
    static let kimiFill = dynamic(
        light: NSColor(srgbRed: 0.16, green: 0.21, blue: 0.34, alpha: 1),
        dark: NSColor(srgbRed: 0.23, green: 0.29, blue: 0.46, alpha: 1)
    )

    // Qwen / Tongyi violet-indigo
    static let qwenBrand = dynamic(
        light: NSColor(srgbRed: 0.38, green: 0.35, blue: 0.91, alpha: 1),
        dark: NSColor(srgbRed: 0.62, green: 0.60, blue: 1.0, alpha: 1)
    )
    static let qwenFill = dynamic(
        light: NSColor(srgbRed: 0.38, green: 0.36, blue: 0.92, alpha: 1),
        dark: NSColor(srgbRed: 0.43, green: 0.40, blue: 0.94, alpha: 1)
    )

    // Zhipu GLM cobalt blue
    static let zhipuBrand = dynamic(
        light: NSColor(srgbRed: 0.18, green: 0.34, blue: 0.88, alpha: 1),
        dark: NSColor(srgbRed: 0.46, green: 0.64, blue: 1.0, alpha: 1)
    )
    static let zhipuFill = dynamic(
        light: NSColor(srgbRed: 0.18, green: 0.35, blue: 0.90, alpha: 1),
        dark: NSColor(srgbRed: 0.22, green: 0.40, blue: 0.93, alpha: 1)
    )

    // Volcengine Ark azure / flame-blue
    static let volcengineBrand = dynamic(
        light: NSColor(srgbRed: 0.08, green: 0.42, blue: 0.92, alpha: 1),
        dark: NSColor(srgbRed: 0.36, green: 0.69, blue: 1.0, alpha: 1)
    )
    static let volcengineFill = dynamic(
        light: NSColor(srgbRed: 0.09, green: 0.44, blue: 0.93, alpha: 1),
        dark: NSColor(srgbRed: 0.13, green: 0.49, blue: 0.95, alpha: 1)
    )

    static func heroFill(for provider: Provider) -> Color {
        switch provider.preset {
        case .deepseek: return deepseekFill
        case .kimi: return kimiFill
        case .qwen: return qwenFill
        case .zhipu: return zhipuFill
        case .volcengine: return volcengineFill
        case nil: return codexAccentFill
        }
    }

    // Compatibility aliases
    static let codexAccent = codexAccentFill
    static let claudeAccent = claudeAccentFill
    static let cardFill = surfacePrimary
    static let subtleFill = surfaceSecondary
    static let border = hairline

    static func accent(for client: AIClient) -> Color {
        accentFill(for: client)
    }

    static func accentFill(for client: AIClient) -> Color {
        switch client {
        case .codex: return codexAccentFill
        case .claude: return claudeAccentFill
        }
    }

    static func accentText(for client: AIClient) -> Color {
        switch client {
        case .codex: return codexAccentText
        case .claude: return claudeAccentText
        }
    }

    static func accentSoftSurface(for client: AIClient) -> Color {
        switch client {
        case .codex: return codexSoftSurface
        case .claude: return claudeSoftSurface
        }
    }

    static func accentBorder(for client: AIClient) -> Color {
        switch client {
        case .codex: return codexBorder
        case .claude: return claudeBorder
        }
    }

    // MARK: - Semantic Status

    static let successFill = dynamic(
        light: NSColor(srgbRed: 0.094, green: 0.416, blue: 0.231, alpha: 1),
        dark: NSColor(srgbRed: 0.322, green: 0.820, blue: 0.522, alpha: 1)
    )
    static let successText = successFill
    static let successSoftSurface = dynamic(
        light: NSColor(srgbRed: 0.094, green: 0.416, blue: 0.231, alpha: 0.10),
        dark: NSColor(srgbRed: 0.322, green: 0.820, blue: 0.522, alpha: 0.14)
    )

    static let warningFill = dynamic(
        light: NSColor(srgbRed: 0.706, green: 0.325, blue: 0.035, alpha: 1),
        dark: NSColor(srgbRed: 0.961, green: 0.690, blue: 0.255, alpha: 1)
    )
    static let warningText = warningFill
    static let warningSoftSurface = dynamic(
        light: NSColor(srgbRed: 0.706, green: 0.325, blue: 0.035, alpha: 0.09),
        dark: NSColor(srgbRed: 0.961, green: 0.690, blue: 0.255, alpha: 0.14)
    )

    static let errorFill = dynamic(
        light: NSColor(srgbRed: 0.729, green: 0.176, blue: 0.125, alpha: 1),
        dark: NSColor(srgbRed: 1.0, green: 0.478, blue: 0.439, alpha: 1)
    )
    static let errorText = errorFill
    static let errorSoftSurface = dynamic(
        light: NSColor(srgbRed: 0.729, green: 0.176, blue: 0.125, alpha: 0.09),
        dark: NSColor(srgbRed: 1.0, green: 0.478, blue: 0.439, alpha: 0.14)
    )

    // MARK: - Model Copy

    static func modelTitle(_ model: String) -> String {
        switch Provider.canonicalModel(fromClaudeModel: model) {
        case "deepseek-flash": return "DeepSeek Flash"
        case "deepseek-v4-pro": return "DeepSeek V4 Pro"
        case "kimi-k3.1-pro": return "Kimi K3.1 Pro"
        case "kimi-k3.1-pro-highspeed": return "Kimi K3.1 Highspeed"
        case "k3.2-flash": return "Kimi K3.2 Flash"
        case "qwen3.7-plus": return "Qwen3.7 Plus"
        case "qwen3.6-plus": return "Qwen3.6 Plus"
        case "qwen4-max": return "Qwen4 Max"
        case "glm-5.4": return "GLM-5.4"
        case "glm-5.3-flash": return "GLM-5.3 Flash"
        case "doubao-seed-code": return "Doubao Seed Code"
        case "doubao-seed-2.0-code": return "Doubao Seed 2.0 Code"
        default: return model
        }
    }

    static func modelSubtitle(_ model: String, client: AIClient) -> String {
        let canonical = Provider.canonicalModel(fromClaudeModel: model)
        if client == .claude && canonical == "deepseek-flash" {
            return "deepseek-flash[1m]"
        }
        return canonical
    }

    static func modelIcon(_ model: String) -> String {
        switch Provider.canonicalModel(fromClaudeModel: model) {
        case "deepseek-v4-pro", "kimi-k3.1-pro", "qwen4-max", "glm-5.4", "doubao-seed-2.0-code":
            return "brain.head.profile"
        default:
            return "bolt.fill"
        }
    }

    static func isFlagshipModel(_ model: String) -> Bool {
        switch Provider.canonicalModel(fromClaudeModel: model) {
        case "deepseek-v4-pro", "kimi-k3.1-pro", "qwen4-max", "glm-5.4", "doubao-seed-2.0-code":
            return true
        default:
            return false
        }
    }

    static func modelTag(_ model: String, client: AIClient) -> String? {
        switch Provider.canonicalModel(fromClaudeModel: model) {
        case "deepseek-flash":
            return client == .claude ? "1M 上下文 · 快速" : "1M · 多模态"
        case "deepseek-v4-pro":
            return "旗舰深度推理"
        case "kimi-k3.1-pro":
            return "1M · 深度推理"
        case "kimi-k3.1-pro-highspeed":
            return "极速输出"
        case "k3.2-flash":
            return "Coding 极速"
        case "qwen3.7-plus":
            return "均衡主力 · 视觉"
        case "qwen3.6-plus":
            return "Coding Plan"
        case "qwen4-max":
            return "旗舰复杂推理"
        case "glm-5.4":
            return "1M · 旗舰多模态"
        case "glm-5.3-flash":
            return "1M · 高性价比"
        case "doubao-seed-code":
            return "256K · 原生视觉"
        case "doubao-seed-2.0-code":
            return "Seed 2.0 加强"
        default:
            return nil
        }
    }

    static func modelSummary(_ model: String) -> String {
        switch Provider.canonicalModel(fromClaudeModel: model) {
        case "deepseek-flash":
            return "响应极快、1M 超长上下文，适合日常编码与检索"
        case "deepseek-v4-pro":
            return "旗舰深度思考能力，适合复杂架构与重构调试"
        case "kimi-k3.1-pro":
            return "1M 超长上下文与长周期编程能力，适合大型仓库重构"
        case "kimi-k3.1-pro-highspeed":
            return "与 K3.1 Pro 同等能力，输出速度提升 2–3 倍"
        case "k3.2-flash":
            return "面向 Kimi Coding 套餐优化，低延迟与 1M 上下文"
        case "qwen3.7-plus":
            return "性能与速度均衡的百炼主力模型，支持视觉与深度思考"
        case "qwen3.6-plus":
            return "百炼 Coding Plan 套餐推荐模型，稳定低延迟"
        case "qwen4-max":
            return "新一代千问旗舰，面向高难度架构设计与复杂代码推理"
        case "glm-5.4":
            return "智谱最新多模态旗舰，1M 上下文与长程 Agent 规划能力"
        case "glm-5.3-flash":
            return "1M 上下文高吞吐版本，兼顾速度与编码性价比"
        case "doubao-seed-code":
            return "专为 Agentic Coding 优化，支持 256K 上下文与视觉看图写码"
        case "doubao-seed-2.0-code":
            return "Seed 2.0 编程加强版，适合复杂多文件工程与排错"
        default:
            return model
        }
    }

    static func customModelHint(for preset: ProviderPreset?) -> String {
        switch preset {
        case .volcengine:
            return "可选择上方模型，或直接填写方舟推理接入点 ID（如 ep-...）及其他开通模型。"
        case .qwen:
            return "也可手动输入其他百炼模型 ID，或点击右侧刷新拉取可用模型（Coding Plan 仅支持套餐内模型）。"
        case .kimi:
            return "也可手动输入其他模型 ID（如 kimi-k3），或点击右侧刷新拉取可用模型。"
        case .zhipu:
            return "也可手动输入其他 GLM 模型 ID（如 glm-5、glm-4.7），或点击右侧刷新拉取模型列表。"
        default:
            return "输入模型 ID，或点击右侧刷新从服务商 /models 列表选择。"
        }
    }

    static func effortLabel(_ effort: String) -> String {
        switch effort {
        case "low": return "低 · 快速"
        case "medium": return "中 · 均衡"
        case "high": return "高 · 推荐"
        case "max": return "最高 · 深度"
        default: return effort.capitalized
        }
    }

    static func effortShortLabel(_ effort: String) -> String {
        switch effort {
        case "low": return "低"
        case "medium": return "中"
        case "high": return "高"
        case "max": return "最高"
        default: return effort.capitalized
        }
    }

    static func effortDescription(_ effort: String) -> String {
        switch effort {
        case "low": return "减少推理步数，响应速度最快，适合简单问答与轻量修改。"
        case "medium": return "平衡响应速度与代码推理深度。"
        case "high": return "速度与推理深度均衡，适合绝大多数开发任务（推荐）。"
        case "max": return "启用最高深度思考预算，适合复杂排错与多文件架构设计。"
        default: return ""
        }
    }
}

struct CapabilityBadge: View {
    let text: String
    let foreground: Color
    let background: Color
    let border: Color?

    init(
        text: String,
        foreground: Color = AppTheme.textSecondary,
        background: Color = AppTheme.surfaceSecondary,
        border: Color? = nil
    ) {
        self.text = text
        self.foreground = foreground
        self.background = background
        self.border = border
    }

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(background, in: Capsule())
            .overlay {
                if let border {
                    Capsule().strokeBorder(border, lineWidth: 0.75)
                }
            }
    }
}

struct StatusPill: View {
    let text: String
    let foreground: Color
    let background: Color
    let systemImage: String?
    let dotColor: Color?

    init(
        _ text: String,
        foreground: Color,
        background: Color,
        systemImage: String? = nil,
        dotColor: Color? = nil
    ) {
        self.text = text
        self.foreground = foreground
        self.background = background
        self.systemImage = systemImage
        self.dotColor = dotColor
    }

    var body: some View {
        HStack(spacing: 4.5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .semibold))
            } else {
                Circle()
                    .fill(dotColor ?? foreground)
                    .frame(width: 6, height: 6)
            }
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(background, in: Capsule())
    }
}
