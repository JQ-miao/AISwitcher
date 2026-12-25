import AppKit
import SwiftUI

enum SponsorChannel: String, CaseIterable, Identifiable {
    case wechat
    case alipay

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wechat: return "微信支付"
        case .alipay: return "支付宝"
        }
    }

    var scanHint: String {
        switch self {
        case .wechat: return "打开微信扫一扫"
        case .alipay: return "打开支付宝扫一扫"
        }
    }

    var placeholderHint: String {
        switch self {
        case .wechat: return "wechat-pay.png"
        case .alipay: return "alipay.png"
        }
    }

    var resourceNames: [String] {
        switch self {
        case .wechat: return ["wechat-pay", "wechat"]
        case .alipay: return ["alipay"]
        }
    }

    var systemIcon: String {
        switch self {
        case .wechat: return "message.fill"
        case .alipay: return "a.circle.fill"
        }
    }

    var brandColor: Color {
        switch self {
        case .wechat:
            return Color(nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(srgbRed: 0.19, green: 0.84, blue: 0.48, alpha: 1)
                    : NSColor(srgbRed: 0.03, green: 0.65, blue: 0.32, alpha: 1)
            })
        case .alipay:
            return Color(nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(srgbRed: 0.34, green: 0.64, blue: 1.0, alpha: 1)
                    : NSColor(srgbRed: 0.09, green: 0.47, blue: 1.0, alpha: 1)
            })
        }
    }

    var softSurface: Color {
        switch self {
        case .wechat:
            return Color(nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(srgbRed: 0.19, green: 0.84, blue: 0.48, alpha: 0.14)
                    : NSColor(srgbRed: 0.03, green: 0.65, blue: 0.32, alpha: 0.09)
            })
        case .alipay:
            return Color(nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(srgbRed: 0.34, green: 0.64, blue: 1.0, alpha: 0.15)
                    : NSColor(srgbRed: 0.09, green: 0.47, blue: 1.0, alpha: 0.09)
            })
        }
    }

    var borderColor: Color {
        switch self {
        case .wechat:
            return Color(nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(srgbRed: 0.19, green: 0.84, blue: 0.48, alpha: 0.32)
                    : NSColor(srgbRed: 0.03, green: 0.65, blue: 0.32, alpha: 0.24)
            })
        case .alipay:
            return Color(nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(srgbRed: 0.34, green: 0.64, blue: 1.0, alpha: 0.34)
                    : NSColor(srgbRed: 0.09, green: 0.47, blue: 1.0, alpha: 0.24)
            })
        }
    }
}

enum SponsorAssets {
    private static let supportedExtensions = ["png", "jpg", "jpeg", "webp"]
    static let githubURL = URL(string: "https://github.com/JQ-miao/AISwitcher")!

    static func qrImage(for channel: SponsorChannel) -> NSImage? {
        for name in channel.resourceNames {
            for ext in supportedExtensions {
                if let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Sponsor"),
                   let image = NSImage(contentsOf: url) {
                    return image
                }
                if let url = Bundle.main.url(forResource: name, withExtension: ext),
                   let image = NSImage(contentsOf: url) {
                    return image
                }
            }
        }
        return nil
    }
}

@MainActor
final class SponsorWindowController: NSObject, NSWindowDelegate {
    static let shared = SponsorWindowController()

    private var window: NSWindow?

    func show() {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let hosting = NSHostingController(rootView: SponsorView { [weak self] in
            self?.close()
        })

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 510, height: 500),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "赞助作者"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.contentViewController = hosting
        window.setContentSize(hosting.view.fittingSize)
        window.center()
        window.delegate = self

        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }
}

struct SponsorView: View {
    var onClose: () -> Void = {}

    @State private var hoveredChannel: SponsorChannel?
    @State private var hoveredGitHub = false

    private let heartAccent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 1.0, green: 0.45, blue: 0.52, alpha: 1)
            : NSColor(srgbRed: 0.88, green: 0.24, blue: 0.34, alpha: 1)
    })

    private let heartSoftSurface = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 1.0, green: 0.45, blue: 0.52, alpha: 0.16)
            : NSColor(srgbRed: 0.88, green: 0.24, blue: 0.34, alpha: 0.10)
    })

    var body: some View {
        VStack(spacing: 18) {
            heroSection
            qrCardsSection
            communityCard
            footerBar
        }
        .padding(.top, 26)
        .padding(.horizontal, 22)
        .padding(.bottom, 18)
        .frame(width: 510)
        .background(AppTheme.settingsCanvas)
    }

    // MARK: - Hero

    private var heroSection: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .shadow(color: Color.black.opacity(0.16), radius: 5, x: 0, y: 2)

                Image(systemName: "heart.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(heartAccent, in: Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(AppTheme.settingsCanvas, lineWidth: 2)
                    )
                    .offset(x: 4, y: 4)
            }

            VStack(spacing: 5) {
                HStack(spacing: 6) {
                    Text("赞助作者")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                    CapabilityBadge(
                        text: "免费开源",
                        foreground: heartAccent,
                        background: heartSoftSurface
                    )
                }

                Text("AI Switcher 完全免费且开源。如果它为你节省了切换模型与配置的时间，欢迎请作者喝杯咖啡，支持项目持续维护与适配更多模型。")
                    .font(.system(size: 12))
                    .foregroundStyle(AppTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 420)
            }
        }
    }

    // MARK: - QR Cards

    private var qrCardsSection: some View {
        HStack(spacing: 14) {
            ForEach(SponsorChannel.allCases) { channel in
                qrCard(for: channel)
            }
        }
    }

    private func qrCard(for channel: SponsorChannel) -> some View {
        let isHovered = hoveredChannel == channel
        let qrImage = SponsorAssets.qrImage(for: channel)

        return VStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: channel.systemIcon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(channel.brandColor)
                Text(channel.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppTheme.textPrimary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(channel.softSurface, in: Capsule())

            ZStack {
                // Keep QR backdrop bright white in both Light and Dark mode for reliable scanning.
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.06), radius: 2, x: 0, y: 1)

                if let qrImage {
                    Image(nsImage: qrImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .padding(10)
                } else {
                    qrPlaceholder(for: channel)
                }
            }
            .frame(width: 172, height: 172)
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        qrImage != nil ? Color.black.opacity(0.08) : channel.borderColor,
                        style: qrImage != nil
                            ? StrokeStyle(lineWidth: 1)
                            : StrokeStyle(lineWidth: 1.2, dash: [5, 4])
                    )
            )

            Text(qrImage != nil ? channel.scanHint : "收款码待添加")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(qrImage != nil ? AppTheme.textSecondary : AppTheme.textTertiary)
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
        .background(AppTheme.surfacePrimary, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(isHovered ? channel.borderColor : AppTheme.hairline, lineWidth: 1)
        )
        .shadow(color: AppTheme.cardShadow, radius: isHovered ? 5 : 2, x: 0, y: isHovered ? 2 : 1)
        .animation(.easeOut(duration: 0.16), value: isHovered)
        .onHover { inside in
            hoveredChannel = inside ? channel : (hoveredChannel == channel ? nil : hoveredChannel)
        }
    }

    private func qrPlaceholder(for channel: SponsorChannel) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "qrcode")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(channel.brandColor.opacity(0.55))

            Text("放入 \(channel.title) 收款码")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color(white: 0.35))

            Text(channel.placeholderHint)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Color(white: 0.52))
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Color.black.opacity(0.05), in: Capsule())
        }
        .padding(12)
    }

    // MARK: - Community Support

    private var communityCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "star.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AppTheme.warningFill)
                .frame(width: 30, height: 30)
                .background(AppTheme.warningSoftSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text("其他支持方式")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                Text("在 GitHub 点个 Star、分享给朋友，或提交 Issue / PR 都是莫大的鼓励。")
                    .font(.system(size: 11))
                    .foregroundStyle(AppTheme.textSecondary)
            }

            Spacer(minLength: 4)

            Button {
                NSWorkspace.shared.open(SponsorAssets.githubURL)
            } label: {
                HStack(spacing: 4) {
                    Text("GitHub")
                        .font(.system(size: 11.5, weight: .medium))
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(hoveredGitHub ? AppTheme.textPrimary : AppTheme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(
                    hoveredGitHub ? AppTheme.surfaceHover : AppTheme.surfaceSecondary,
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(AppTheme.hairline, lineWidth: 0.8)
                )
            }
            .buttonStyle(.plain)
            .onHover { hoveredGitHub = $0 }
            .help("在浏览器中打开 AI Switcher GitHub 仓库")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(AppTheme.surfacePrimary, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(AppTheme.hairline, lineWidth: 1)
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            Text("感谢每一位开源用户与赞助者的支持")
                .font(.system(size: 11))
                .foregroundStyle(AppTheme.textTertiary)
            Spacer()
            Button("关闭") {
                onClose()
            }
            .keyboardShortcut(.cancelAction)
            .controlSize(.regular)
        }
    }
}
