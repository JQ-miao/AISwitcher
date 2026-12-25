import AppKit
import SwiftUI
import SwitcherKit

enum BrandMark {
    case openai
    case claude
    case deepseek
    case kimi
    case qwen
    case zhipu
    case volcengine

    static func forClient(_ client: AIClient) -> BrandMark {
        switch client {
        case .codex: return .openai
        case .claude: return .claude
        }
    }

    static func forPreset(_ preset: ProviderPreset) -> BrandMark {
        switch preset {
        case .deepseek: return .deepseek
        case .kimi: return .kimi
        case .qwen: return .qwen
        case .zhipu: return .zhipu
        case .volcengine: return .volcengine
        }
    }

    static func forProvider(_ provider: Provider) -> BrandMark? {
        if let preset = provider.preset {
            return forPreset(preset)
        }
        let host = URL(string: provider.normalizedBaseURL)?.host?.lowercased() ?? ""
        let lowerName = provider.name.lowercased()
        if host.contains("openai.com") || lowerName.contains("openai") || lowerName.contains("chatgpt") {
            return .openai
        }
        if host.contains("anthropic.com") || lowerName.contains("claude") || lowerName.contains("anthropic") {
            return .claude
        }
        if host.contains("deepseek") || lowerName.contains("deepseek") {
            return .deepseek
        }
        if host.contains("moonshot") || host.contains("kimi") || lowerName.contains("kimi") || lowerName.contains("moonshot") {
            return .kimi
        }
        if host.contains("dashscope") || host.contains("aliyuncs") || lowerName.contains("qwen") || lowerName.contains("千问") || lowerName.contains("百炼") {
            return .qwen
        }
        if host.contains("bigmodel") || host.contains("z.ai") || lowerName.contains("glm") || lowerName.contains("智谱") {
            return .zhipu
        }
        if host.contains("volces") || host.contains("bytepluses") || lowerName.contains("火山") || lowerName.contains("豆包") || lowerName.contains("doubao") {
            return .volcengine
        }
        return nil
    }

    var brandColor: Color {
        switch self {
        case .openai: return AppTheme.codexAccentText
        case .claude: return AppTheme.claudeAccentText
        case .deepseek: return AppTheme.deepseekBrand
        case .kimi: return AppTheme.kimiBrand
        case .qwen: return AppTheme.qwenBrand
        case .zhipu: return AppTheme.zhipuBrand
        case .volcengine: return AppTheme.volcengineBrand
        }
    }

    private var operations: [PathOp] {
        switch self {
        case .openai: return Self.openaiOps
        case .claude: return Self.claudeOps
        case .deepseek: return Self.deepseekOps
        case .kimi: return Self.kimiOps
        case .qwen: return Self.qwenOps
        case .zhipu: return Self.zhipuOps
        case .volcengine: return Self.volcengineOps
        }
    }

    func cgPath(fitting size: CGSize) -> CGPath {
        let base = CGMutablePath()
        for op in operations {
            switch op {
            case .m(let x, let y):
                base.move(to: CGPoint(x: x, y: y))
            case .l(let x, let y):
                base.addLine(to: CGPoint(x: x, y: y))
            case .c(let x1, let y1, let x2, let y2, let x, let y):
                base.addCurve(to: CGPoint(x: x, y: y),
                              control1: CGPoint(x: x1, y: y1),
                              control2: CGPoint(x: x2, y: y2))
            case .z:
                base.closeSubpath()
            }
        }
        let scale = min(size.width, size.height) / 24.0
        let dx = (size.width - 24.0 * scale) / 2.0
        let dy = (size.height - 24.0 * scale) / 2.0
        var transform = CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale)
        return base.copy(using: &transform) ?? base
    }

    func templateNSImage(size: CGFloat = 15) -> NSImage {
        let imgSize = NSSize(width: size, height: size)
        let image = NSImage(size: imgSize, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.addPath(self.cgPath(fitting: rect.size))
            NSColor.labelColor.setFill()
            ctx.fillPath()
            return true
        }
        image.isTemplate = true
        return image
    }

    private enum PathOp {
        case m(CGFloat, CGFloat)
        case l(CGFloat, CGFloat)
        case c(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)
        case z
    }

    // Official OpenAI blossom (24x24 viewBox)
    private static let openaiOps: [PathOp] = [
        .m(22.282, 9.821),
        .c(22.823, 8.186, 22.635, 6.398, 21.766, 4.911),
        .c(20.456, 2.633, 17.826, 1.461, 15.256, 2.011),
        .c(13.808, 0.4, 11.612, -0.316, 9.493, 0.131),
        .c(7.374, 0.579, 5.654, 2.122, 4.981, 4.18),
        .c(3.294, 4.528, 1.838, 5.584, 0.983, 7.08),
        .c(-0.339, 9.355, -0.039, 12.225, 1.726, 14.177),
        .c(1.181, 15.811, 1.367, 17.601, 2.236, 19.088),
        .c(3.547, 21.368, 6.18, 22.54, 8.751, 21.988),
        .c(9.896, 23.275, 11.538, 24.007, 13.26, 24),
        .c(15.894, 24.001, 18.226, 22.301, 19.032, 19.794),
        .c(20.719, 19.446, 22.175, 18.39, 23.029, 16.894),
        .c(24.335, 14.623, 24.034, 11.769, 22.282, 9.821),
        .m(13.26, 22.43),
        .c(12.209, 22.431, 11.191, 22.063, 10.384, 21.39),
        .l(10.525, 21.309),
        .l(15.304, 18.551),
        .c(15.545, 18.408, 15.693, 18.15, 15.696, 17.87),
        .l(15.696, 11.133),
        .l(17.716, 12.301),
        .c(17.736, 12.311, 17.751, 12.331, 17.754, 12.353),
        .l(17.754, 17.936),
        .c(17.749, 20.416, 15.74, 22.425, 13.26, 22.43),
        .m(3.6, 18.304),
        .c(3.072, 17.394, 2.883, 16.326, 3.065, 15.29),
        .l(3.207, 15.375),
        .l(7.99, 18.134),
        .c(8.231, 18.275, 8.529, 18.275, 8.77, 18.134),
        .l(14.613, 14.765),
        .l(14.613, 17.097),
        .c(14.612, 17.122, 14.6, 17.145, 14.58, 17.159),
        .l(9.74, 19.95),
        .c(7.59, 21.188, 4.843, 20.452, 3.6, 18.304),
        .m(2.34, 7.896),
        .c(2.872, 6.98, 3.71, 6.282, 4.706, 5.923),
        .l(4.706, 11.6),
        .c(4.703, 11.879, 4.851, 12.138, 5.094, 12.277),
        .l(10.909, 15.631),
        .l(8.889, 16.799),
        .c(8.867, 16.81, 8.84, 16.81, 8.818, 16.799),
        .l(3.988, 14.013),
        .c(1.841, 12.769, 1.104, 10.023, 2.34, 7.872),
        .z,
        .m(18.937, 11.751),
        .l(13.104, 8.364),
        .l(15.119, 7.2),
        .c(15.141, 7.189, 15.168, 7.189, 15.19, 7.2),
        .l(20.02, 9.991),
        .c(21.528, 10.86, 22.399, 12.523, 22.254, 14.258),
        .c(22.109, 15.993, 20.976, 17.488, 19.344, 18.096),
        .l(19.344, 12.418),
        .c(19.335, 12.139, 19.181, 11.886, 18.937, 11.751),
        .m(20.947, 8.728),
        .l(20.806, 8.643),
        .l(16.032, 5.861),
        .c(15.789, 5.72, 15.49, 5.72, 15.247, 5.861),
        .l(9.409, 9.23),
        .l(9.409, 6.897),
        .c(9.407, 6.873, 9.418, 6.85, 9.437, 6.836),
        .l(14.267, 4.049),
        .c(15.778, 3.179, 17.656, 3.261, 19.086, 4.259),
        .c(20.516, 5.256, 21.241, 6.99, 20.947, 8.709),
        .z,
        .m(8.307, 12.863),
        .l(6.287, 11.699),
        .c(6.266, 11.687, 6.252, 11.666, 6.249, 11.642),
        .l(6.249, 6.075),
        .c(6.252, 4.332, 7.262, 2.748, 8.841, 2.008),
        .c(10.42, 1.269, 12.283, 1.508, 13.624, 2.622),
        .l(13.482, 2.702),
        .l(8.704, 5.46),
        .c(8.463, 5.603, 8.314, 5.861, 8.311, 6.141),
        .z,
        .m(9.404, 10.498),
        .l(12.006, 8.998),
        .l(14.613, 10.498),
        .l(14.613, 13.497),
        .l(12.016, 14.997),
        .l(9.409, 13.497),
        .z,
    ]

    // Official Claude starburst (24x24 viewBox)
    private static let claudeOps: [PathOp] = [
        .m(4.714, 15.956),
        .l(9.432, 13.308),
        .l(9.511, 13.078),
        .l(9.431, 12.95),
        .l(9.201, 12.95),
        .l(8.411, 12.902),
        .l(5.716, 12.829),
        .l(3.379, 12.732),
        .l(1.114, 12.61),
        .l(0.544, 12.489),
        .l(0.009, 11.785),
        .l(0.064, 11.432),
        .l(0.544, 11.111),
        .l(1.229, 11.171),
        .l(2.747, 11.275),
        .l(5.024, 11.432),
        .l(6.675, 11.53),
        .l(9.122, 11.785),
        .l(9.511, 11.785),
        .l(9.565, 11.627),
        .l(9.432, 11.53),
        .l(9.329, 11.432),
        .l(6.973, 9.836),
        .l(4.423, 8.148),
        .l(3.087, 7.176),
        .l(2.365, 6.685),
        .l(2, 6.223),
        .l(1.842, 5.215),
        .l(2.498, 4.493),
        .l(3.378, 4.553),
        .l(3.602, 4.614),
        .l(4.495, 5.3),
        .l(6.401, 6.776),
        .l(8.891, 8.609),
        .l(9.255, 8.913),
        .l(9.401, 8.809),
        .l(9.419, 8.737),
        .l(9.255, 8.463),
        .l(7.901, 6.017),
        .l(6.456, 3.527),
        .l(5.812, 2.495),
        .l(5.642, 1.876),
        .c(5.578, 1.638, 5.543, 1.393, 5.539, 1.147),
        .l(6.287, 0.133),
        .l(6.7, 0),
        .l(7.695, 0.134),
        .l(8.115, 0.498),
        .l(8.734, 1.913),
        .l(9.735, 4.14),
        .l(11.29, 7.17),
        .l(11.745, 8.068),
        .l(11.988, 8.9),
        .l(12.078, 9.155),
        .l(12.237, 9.155),
        .l(12.237, 9.01),
        .l(12.364, 7.304),
        .l(12.601, 5.209),
        .l(12.831, 2.514),
        .l(12.911, 1.754),
        .l(13.287, 0.844),
        .l(14.034, 0.352),
        .l(14.617, 0.632),
        .l(15.097, 1.317),
        .l(15.03, 1.761),
        .l(14.744, 3.612),
        .l(14.186, 6.515),
        .l(13.821, 8.457),
        .l(14.034, 8.457),
        .l(14.277, 8.215),
        .l(15.26, 6.909),
        .l(16.912, 4.845),
        .l(17.64, 4.025),
        .l(18.49, 3.121),
        .l(19.037, 2.69),
        .l(20.069, 2.69),
        .l(20.828, 3.819),
        .l(20.488, 4.985),
        .l(19.425, 6.332),
        .l(18.545, 7.474),
        .l(17.282, 9.174),
        .l(16.492, 10.534),
        .l(16.566, 10.644),
        .l(16.754, 10.624),
        .l(19.607, 10.018),
        .l(21.149, 9.738),
        .l(22.989, 9.423),
        .l(23.821, 9.811),
        .l(23.911, 10.206),
        .l(23.584, 11.013),
        .l(21.617, 11.499),
        .l(19.31, 11.961),
        .l(15.874, 12.774),
        .l(15.831, 12.804),
        .l(15.88, 12.865),
        .l(17.428, 13.011),
        .l(18.09, 13.047),
        .l(19.71, 13.047),
        .l(22.728, 13.272),
        .l(23.518, 13.794),
        .l(23.991, 14.432),
        .l(23.911, 14.917),
        .l(22.698, 15.537),
        .l(21.058, 15.148),
        .l(17.233, 14.238),
        .l(15.923, 13.909),
        .l(15.74, 13.909),
        .l(15.74, 14.019),
        .l(16.833, 15.087),
        .l(18.836, 16.897),
        .l(21.344, 19.227),
        .l(21.471, 19.805),
        .l(21.15, 20.26),
        .l(20.81, 20.211),
        .l(18.606, 18.554),
        .l(17.756, 17.807),
        .l(15.831, 16.187),
        .l(15.704, 16.187),
        .l(15.704, 16.357),
        .l(16.147, 17.006),
        .l(18.49, 20.527),
        .l(18.612, 21.607),
        .l(18.442, 21.96),
        .l(17.835, 22.173),
        .l(17.167, 22.051),
        .l(15.795, 20.127),
        .l(14.38, 17.959),
        .l(13.239, 16.016),
        .l(13.099, 16.096),
        .l(12.425, 23.35),
        .l(12.109, 23.72),
        .l(11.381, 24),
        .l(10.774, 23.539),
        .l(10.452, 22.792),
        .l(10.774, 21.316),
        .l(11.162, 19.392),
        .l(11.478, 17.862),
        .l(11.763, 15.962),
        .l(11.933, 15.33),
        .l(11.921, 15.288),
        .l(11.781, 15.306),
        .l(10.349, 17.273),
        .l(8.169, 20.218),
        .l(6.445, 22.063),
        .l(6.032, 22.227),
        .l(5.316, 21.857),
        .l(5.382, 21.195),
        .l(5.783, 20.606),
        .l(8.169, 17.57),
        .l(9.608, 15.688),
        .l(10.537, 14.602),
        .l(10.531, 14.444),
        .l(10.476, 14.444),
        .l(4.138, 18.56),
        .l(3.008, 18.706),
        .l(2.523, 18.25),
        .l(2.583, 17.504),
        .l(2.814, 17.261),
        .l(4.721, 15.949),
        .z,
    ]

    // Official DeepSeek whale (24x24 viewBox)
    private static let deepseekOps: [PathOp] = [
        .m(23.75, 4.927),
        .c(23.505, 4.807, 23.41, 5.035, 23.268, 5.151),
        .c(23.219, 5.189, 23.178, 5.238, 23.137, 5.281),
        .c(22.78, 5.665, 22.364, 5.915, 21.822, 5.885),
        .c(21.026, 5.841, 20.348, 6.092, 19.748, 6.703),
        .c(19.621, 5.949, 19.197, 5.5, 18.553, 5.211),
        .c(18.215, 5.061, 17.873, 4.911, 17.638, 4.585),
        .c(17.473, 4.354, 17.428, 4.095, 17.345, 3.841),
        .c(17.293, 3.688, 17.24, 3.531, 17.065, 3.504),
        .c(16.873, 3.474, 16.799, 3.634, 16.724, 3.769),
        .c(16.424, 4.319, 16.308, 4.927, 16.318, 5.541),
        .c(16.345, 6.923, 16.926, 8.023, 18.08, 8.807),
        .c(18.212, 8.897, 18.246, 8.987, 18.204, 9.118),
        .c(18.125, 9.388, 18.032, 9.649, 17.949, 9.918),
        .c(17.897, 10.091, 17.819, 10.129, 17.635, 10.053),
        .c(17.013, 9.785, 16.447, 9.401, 15.97, 8.92),
        .c(15.15, 8.123, 14.407, 7.243, 13.481, 6.554),
        .c(13.267, 6.395, 13.046, 6.243, 12.821, 6.1),
        .c(11.877, 5.178, 12.946, 4.421, 13.193, 4.332),
        .c(13.452, 4.239, 13.283, 3.916, 12.446, 3.92),
        .c(11.611, 3.924, 10.846, 4.205, 9.872, 4.579),
        .c(9.729, 4.636, 9.546, 4.732, 9.426, 4.709),
        .c(8.515, 4.538, 7.584, 4.506, 6.663, 4.613),
        .c(4.857, 4.816, 3.413, 5.673, 2.353, 7.138),
        .c(1.078, 8.898, 0.779, 10.897, 1.146, 12.984),
        .c(1.531, 15.181, 2.648, 17.003, 4.366, 18.426),
        .c(6.146, 19.9, 8.196, 20.623, 10.535, 20.484),
        .c(11.955, 20.403, 13.538, 20.211, 15.321, 18.695),
        .c(15.771, 18.919, 16.243, 19.008, 17.028, 19.076),
        .c(17.631, 19.133, 18.212, 19.046, 18.662, 18.953),
        .c(19.366, 18.803, 19.317, 18.149, 19.062, 18.027),
        .c(16.997, 17.061, 17.45, 17.454, 17.038, 17.137),
        .c(18.088, 15.889, 19.67, 14.593, 20.288, 10.396),
        .c(20.337, 10.062, 20.295, 9.853, 20.288, 9.582),
        .c(20.285, 9.419, 20.322, 9.354, 20.508, 9.335),
        .c(21.027, 9.281, 21.531, 9.126, 21.99, 8.878),
        .c(23.328, 8.144, 23.857, 6.939, 23.985, 5.493),
        .c(24.004, 5.273, 23.981, 5.043, 23.749, 4.928),
        .m(12.097, 17.938),
        .c(10.095, 16.358, 9.125, 15.838, 8.724, 15.86),
        .c(8.349, 15.881, 8.416, 16.312, 8.499, 16.593),
        .c(8.585, 16.87, 8.697, 17.061, 8.855, 17.304),
        .c(8.964, 17.466, 9.039, 17.706, 8.747, 17.884),
        .c(8.102, 18.287, 6.981, 17.75, 6.927, 17.724),
        .c(5.624, 16.954, 4.533, 15.934, 3.764, 14.542),
        .c(3.023, 13.2, 2.592, 11.762, 2.521, 10.227),
        .c(2.501, 9.855, 2.611, 9.724, 2.977, 9.657),
        .c(3.46, 9.565, 3.956, 9.552, 4.443, 9.62),
        .c(6.486, 9.92, 8.225, 10.838, 9.683, 12.29),
        .c(10.515, 13.119, 11.145, 14.107, 11.793, 15.073),
        .c(12.483, 16.1, 13.225, 17.077, 14.17, 17.877),
        .c(14.503, 18.158, 14.77, 18.372, 15.024, 18.53),
        .c(14.256, 18.615, 12.974, 18.634, 12.097, 17.938),
        .m(13.057, 11.739),
        .c(13.057, 11.634, 13.113, 11.537, 13.204, 11.484),
        .c(13.295, 11.432, 13.407, 11.432, 13.498, 11.484),
        .c(13.589, 11.537, 13.645, 11.634, 13.645, 11.739),
        .c(13.646, 11.818, 13.615, 11.893, 13.559, 11.949),
        .c(13.503, 12.005, 13.428, 12.036, 13.349, 12.035),
        .c(13.271, 12.036, 13.195, 12.005, 13.14, 11.949),
        .c(13.085, 11.893, 13.054, 11.817, 13.056, 11.739),
        .m(16.036, 13.276),
        .c(15.844, 13.354, 15.653, 13.422, 15.47, 13.43),
        .c(15.194, 13.439, 14.924, 13.352, 14.705, 13.185),
        .c(14.443, 12.965, 14.255, 12.842, 14.175, 12.455),
        .c(14.149, 12.267, 14.154, 12.075, 14.191, 11.889),
        .c(14.259, 11.574, 14.183, 11.373, 13.963, 11.189),
        .c(13.783, 11.039, 13.555, 10.999, 13.303, 10.999),
        .c(13.216, 10.995, 13.132, 10.969, 13.059, 10.923),
        .c(12.954, 10.87, 12.868, 10.739, 12.95, 10.578),
        .c(13.002, 10.503, 13.064, 10.435, 13.135, 10.377),
        .c(13.475, 10.182, 13.869, 10.247, 14.233, 10.392),
        .c(14.57, 10.531, 14.825, 10.785, 15.192, 11.144),
        .c(15.567, 11.578, 15.634, 11.699, 15.848, 12.024),
        .c(16.016, 12.28, 16.171, 12.542, 16.276, 12.842),
        .c(16.339, 13.028, 16.256, 13.182, 16.036, 13.276),
    ]

    // Kimi / Moonshot crescent moon & star (24x24 viewBox)
    private static let kimiOps: [PathOp] = [
        .m(13.1, 2.4),
        .c(7.2, 2.2, 2.4, 6.5, 2.4, 11.9),
        .c(2.4, 17.4, 6.8, 21.7, 12.3, 21.7),
        .c(16.2, 21.7, 19.6, 19.6, 21.2, 16.4),
        .c(19.4, 17.2, 17.0, 17.5, 14.6, 16.7),
        .c(10.6, 15.3, 8.4, 13.2, 8.4, 10.2),
        .c(8.4, 6.8, 10.3, 4.1, 13.1, 2.4),
        .z,
        .m(18.2, 3.0),
        .c(18.5, 5.3, 19.6, 6.4, 21.9, 6.7),
        .c(19.6, 7.0, 18.5, 8.1, 18.2, 10.4),
        .c(17.9, 8.1, 16.8, 7.0, 14.5, 6.7),
        .c(16.8, 6.4, 17.9, 5.3, 18.2, 3.0),
        .z,
    ]

    // Qwen / Tongyi four-pointed geometric star emblem (24x24 viewBox)
    private static let qwenOps: [PathOp] = [
        // Outer star (clockwise)
        .m(12.0, 1.4),
        .c(13.8, 6.8, 17.2, 10.2, 22.6, 12.0),
        .c(17.2, 13.8, 13.8, 17.2, 12.0, 22.6),
        .c(10.2, 17.2, 6.8, 13.8, 1.4, 12.0),
        .c(6.8, 10.2, 10.2, 6.8, 12.0, 1.4),
        .z,
        // Inner ring cutout (counter-clockwise)
        .m(12.0, 7.2),
        .l(7.2, 12.0),
        .l(12.0, 16.8),
        .l(16.8, 12.0),
        .z,
        // Center diamond core (clockwise)
        .m(12.0, 9.7),
        .l(14.3, 12.0),
        .l(12.0, 14.3),
        .l(9.7, 12.0),
        .z,
    ]

    // Zhipu GLM geometric Z prism (24x24 viewBox)
    private static let zhipuOps: [PathOp] = [
        .m(3.5, 3.4),
        .l(20.5, 3.4),
        .l(20.5, 6.9),
        .l(9.8, 16.6),
        .l(20.5, 16.6),
        .l(20.5, 20.6),
        .l(3.5, 20.6),
        .l(3.5, 17.1),
        .l(14.2, 7.4),
        .l(3.5, 7.4),
        .z,
    ]

    // Volcengine Ark twin faceted peaks (24x24 viewBox)
    private static let volcengineOps: [PathOp] = [
        // Outer mountain peaks (clockwise)
        .m(1.8, 19.8),
        .l(10.2, 4.0),
        .l(14.4, 11.6),
        .l(16.4, 8.2),
        .l(22.2, 19.8),
        .l(16.6, 19.8),
        .l(14.4, 15.4),
        .l(12.0, 19.8),
        .z,
        // Inner primary facet cutout (counter-clockwise)
        .m(10.2, 9.6),
        .l(7.0, 16.4),
        .l(11.2, 16.4),
        .z,
    ]
}

struct BrandMarkShape: Shape {
    let mark: BrandMark

    func path(in rect: CGRect) -> Path {
        Path(mark.cgPath(fitting: rect.size))
    }
}

struct BrandIcon: View {
    let mark: BrandMark
    let size: CGFloat

    init(_ mark: BrandMark, size: CGFloat = 14) {
        self.mark = mark
        self.size = size
    }

    var body: some View {
        BrandMarkShape(mark: mark)
            .fill(.foreground)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct ProviderBrandIcon: View {
    let provider: Provider
    let size: CGFloat

    init(_ provider: Provider, size: CGFloat = 14) {
        self.provider = provider
        self.size = size
    }

    var body: some View {
        if let mark = BrandMark.forProvider(provider) {
            BrandIcon(mark, size: size)
        } else {
            Image(systemName: "network")
                .font(.system(size: size * 0.88, weight: .semibold))
                .frame(width: size, height: size)
        }
    }
}
