import SwiftUI
import ServiceManagement
import SwitcherKit

@main
enum Entry {
    @MainActor static func main() {
        let arguments = CommandLine.arguments
        if let flag = arguments.dropFirst().first, flag == "--codex-auth" || flag == "--claude-auth" {
            guard arguments.count == 3, let id = UUID(uuidString: arguments[2]) else { exit(1) }
            do {
                if flag == "--codex-auth" {
                    try ProfileStore.local.supplyCodexCredential(id: id)
                } else {
                    try ProfileStore.local.supplyClaudeCredential(id: id)
                }
            } catch {
                exit(1)
            }
            return
        }
        SwitcherApp.main()
    }
}

struct SwitcherApp: App {
    @StateObject private var controller = SwitchController()

    var body: some Scene {
        MenuBarExtra("AI Switcher", systemImage: "arrow.left.arrow.right") {
            SwitchMenu(controller: controller)
        }
        .menuBarExtraStyle(.window)

        Settings {
            ProviderSettings(controller: controller)
        }
    }
}

struct SwitchMenu: View {
    @ObservedObject var controller: SwitchController
    @Environment(\.openSettings) private var openSettings
    @State private var selectedClient: AIClient = .codex
    @State private var startsOnLogin = false
    @State private var hoveredRow: String?
    @State private var hoveredControl: String?

    private var accentFill: Color { AppTheme.accentFill(for: selectedClient) }
    private var accentText: Color { AppTheme.accentText(for: selectedClient) }
    private var accentSoft: Color { AppTheme.accentSoftSurface(for: selectedClient) }
    private var accentBorder: Color { AppTheme.accentBorder(for: selectedClient) }

    private var visibleProfiles: [Provider] {
        selectedClient == .claude ? controller.claudeCompatibleProfiles : controller.profiles
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            clientSwitcher
            engineList
            quickActions
            feedbackBanner
            Rectangle()
                .fill(AppTheme.hairline)
                .frame(height: 1)
            footer
        }
        .padding(14)
        .frame(width: 412)
        .background(
            ZStack {
                Rectangle().fill(.regularMaterial)
                AppTheme.popoverTint
            }
            .ignoresSafeArea()
        )
        .disabled(controller.busy)
        .tint(accentFill)
        .onAppear {
            controller.refresh()
            startsOnLogin = SMAppService.mainApp.status == .enabled
        }
        .onChange(of: selectedClient) {
            controller.refreshRunningStates()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                .shadow(color: Color.black.opacity(0.14), radius: 2, x: 0, y: 1)
            VStack(alignment: .leading, spacing: 1.5) {
                Text("AI Switcher")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                Text(summaryLine)
                    .font(.system(size: 11))
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if controller.busy {
                ProgressView()
                    .controlSize(.small)
            }
            sponsorPillButton
        }
    }

    private var sponsorPillButton: some View {
        let isHovered = hoveredControl == "sponsor"
        return Button(action: openSponsorWindow) {
            HStack(spacing: 5) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 10.5, weight: .bold))
                Text("赞助作者")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(
                LinearGradient(
                    colors: isHovered
                        ? [Color(red: 0.96, green: 0.27, blue: 0.42), Color(red: 0.99, green: 0.48, blue: 0.30)]
                        : [Color(red: 0.91, green: 0.24, blue: 0.38), Color(red: 0.95, green: 0.43, blue: 0.28)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(isHovered ? 0.35 : 0.18), lineWidth: 0.8)
            )
            .shadow(
                color: Color(red: 0.92, green: 0.26, blue: 0.38).opacity(isHovered ? 0.42 : 0.26),
                radius: isHovered ? 6 : 3.5,
                x: 0,
                y: isHovered ? 2.5 : 1.5
            )
            .scaleEffect(isHovered ? 1.03 : 1.0)
            .animation(.snappy(duration: 0.16), value: isHovered)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            hoveredControl = inside ? "sponsor" : (hoveredControl == "sponsor" ? nil : hoveredControl)
        }
        .help("请作者喝杯咖啡，支持 AI Switcher 持续维护")
        .accessibilityLabel("赞助作者")
    }

    private var summaryLine: String {
        switch controller.switchedCount {
        case 0: return "ChatGPT & Claude 均使用原始核心"
        case 2: return "ChatGPT & Claude 均已切换核心"
        default:
            return controller.codexCanRestore ? "ChatGPT 已切换 · Claude 原始" : "Claude 已切换 · ChatGPT 原始"
        }
    }

    // MARK: - Segmented Client Switcher

    private var clientSwitcher: some View {
        HStack(spacing: 3) {
            ForEach(AIClient.allCases) { client in
                clientTabCard(for: client)
            }
        }
        .padding(3)
        .background(
            AppTheme.segmentedTrack,
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(AppTheme.hairline, lineWidth: 1)
        )
    }

    private func clientTabCard(for client: AIClient) -> some View {
        let isSelected = selectedClient == client
        let isHovered = hoveredControl == "tab-\(client.rawValue)" && !isSelected
        let active = controller.active(for: client)
        let canRestore = controller.canRestore(for: client)
        let hasError = controller.clientProblem(for: client) != nil
        let clientFill = AppTheme.accentFill(for: client)
        let clientText = AppTheme.accentText(for: client)

        let dotColor: Color = hasError
            ? AppTheme.warningFill
            : (canRestore ? clientFill : AppTheme.textTertiary.opacity(0.4))

        let statusText: String = {
            if hasError { return "配置异常" }
            if let active { return AppTheme.modelSubtitle(active.model, client: client) }
            return canRestore ? "已切换" : "原始配置"
        }()

        return Button {
            withAnimation(.snappy(duration: 0.18)) {
                selectedClient = client
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5.5) {
                    BrandIcon(.forClient(client), size: 13)
                        .foregroundStyle(isSelected ? clientText : AppTheme.textSecondary)
                    Text(client.fullTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isSelected ? AppTheme.textPrimary : AppTheme.textSecondary)
                    Spacer(minLength: 2)
                    Circle()
                        .fill(dotColor)
                        .frame(width: 6.5, height: 6.5)
                }
                Text(statusText)
                    .font(.system(size: 10.5, design: active != nil ? .monospaced : .default))
                    .foregroundStyle(isSelected ? AppTheme.textSecondary : AppTheme.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .fill(AppTheme.segmentedActivePill)
                        .shadow(color: AppTheme.cardShadow, radius: 2, x: 0, y: 1)
                } else if isHovered {
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .fill(AppTheme.surfaceHover)
                }
            }
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .strokeBorder(AppTheme.hairline, lineWidth: 0.8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            let key = "tab-\(client.rawValue)"
            hoveredControl = inside ? key : (hoveredControl == key ? nil : hoveredControl)
        }
    }

    // MARK: - Engine Selection List

    private var totalModelRows: Int {
        visibleProfiles.reduce(0) { $0 + modelChoices(for: $1).count }
    }

    private var engineList: some View {
        VStack(spacing: 10) {
            originalConfigCard

            if visibleProfiles.isEmpty {
                emptyProviderCard
            } else if totalModelRows <= 4 && visibleProfiles.count <= 2 {
                VStack(spacing: 10) {
                    ForEach(visibleProfiles) { provider in
                        providerGroup(provider)
                    }
                }
            } else {
                let estimatedHeight = CGFloat(visibleProfiles.count) * 72 + CGFloat(totalModelRows) * 58
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(visibleProfiles) { provider in
                            providerGroup(provider)
                        }
                    }
                    .padding(.vertical, 1)
                }
                .frame(height: min(340, estimatedHeight))
            }
        }
    }

    private var originalConfigCard: some View {
        let isOriginal = !controller.canRestore(for: selectedClient) && controller.clientProblem(for: selectedClient) == nil
        let isRunning = controller.isRunning(for: selectedClient)
        let rowID = "original-\(selectedClient.rawValue)"
        let actionKey = "action-\(rowID)"

        return engineRow(
            id: rowID,
            title: "原始配置",
            subtitle: selectedClient == .codex ? "恢复切换前的 Codex 设置" : "恢复切换前的 Claude Code 设置",
            subtitleMonospaced: false,
            badge: nil,
            icon: "arrow.uturn.backward",
            selected: isOriginal,
            monochromeActive: true
        ) {
            if isOriginal {
                rowActionButton(
                    key: actionKey,
                    title: isRunning ? "唤醒" : "启动",
                    systemImage: isRunning ? "arrow.up.forward.app" : "play.fill",
                    prominent: true,
                    monochrome: true,
                    helpText: isRunning
                        ? "唤醒正在运行的 \(selectedClient.appName)"
                        : "启动 \(selectedClient.appName)"
                ) {
                    controller.openClient(selectedClient)
                }
            } else if controller.canRestore(for: selectedClient) {
                rowActionButton(
                    key: actionKey,
                    title: "恢复",
                    systemImage: "arrow.uturn.backward",
                    prominent: false,
                    monochrome: true,
                    helpText: "恢复 \(selectedClient.fullTitle) 原始配置"
                ) {
                    controller.restoreClient(selectedClient)
                }
            }
        }
        .background(AppTheme.surfacePrimary)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(AppTheme.hairline, lineWidth: 1)
        )
        .shadow(color: AppTheme.cardShadow, radius: 2, x: 0, y: 1)
    }

    private func providerGroup(_ provider: Provider) -> some View {
        let models = modelChoices(for: provider)
        let active = controller.active(for: selectedClient)
        let isProviderActive = active?.id == provider.id
        let isRunning = controller.isRunning(for: selectedClient)
        let currentEffort = (isProviderActive ? active?.effort : nil) ?? provider.effort

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5.5) {
                ProviderBrandIcon(provider, size: 13.5)
                    .foregroundStyle(BrandMark.forProvider(provider)?.brandColor ?? AppTheme.textTertiary)
                Text(provider.name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppTheme.textSecondary)
                Spacer()
                let endpointText: String = {
                    if selectedClient == .claude, let endpoint = try? provider.claudeEndpoint() {
                        return endpoint.replacingOccurrences(of: "https://", with: "")
                    }
                    return provider.normalizedBaseURL.replacingOccurrences(of: "https://", with: "")
                }()
                Text(endpointText)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(AppTheme.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(Array(models.enumerated()), id: \.element) { index, model in
                    let isSelected = isProviderActive && active?.model == model
                    let rowID = "\(provider.id.uuidString)-\(model)"
                    let actionKey = "action-\(rowID)"

                    if index > 0 {
                        Rectangle()
                            .fill(AppTheme.hairline)
                            .frame(height: 1)
                            .padding(.leading, 50)
                    }

                    engineRow(
                        id: rowID,
                        title: AppTheme.modelTitle(model),
                        subtitle: AppTheme.modelSubtitle(model, client: selectedClient),
                        subtitleMonospaced: true,
                        badge: AppTheme.modelTag(model, client: selectedClient),
                        icon: AppTheme.modelIcon(model),
                        selected: isSelected,
                        monochromeActive: false
                    ) {
                        if isSelected {
                            rowActionButton(
                                key: actionKey,
                                title: isRunning ? "唤醒" : "启动",
                                systemImage: isRunning ? "arrow.up.forward.app" : "play.fill",
                                prominent: true,
                                monochrome: false,
                                helpText: isRunning
                                    ? "模型已生效，直接唤醒正在运行的 \(selectedClient.appName)（不重启）"
                                    : "模型已生效，立即启动 \(selectedClient.appName)"
                            ) {
                                controller.openClient(selectedClient)
                            }
                        } else {
                            HStack(spacing: 5) {
                                rowActionButton(
                                    key: actionKey,
                                    title: isRunning ? "应用并唤醒" : "应用并启动",
                                    systemImage: nil,
                                    prominent: false,
                                    monochrome: false,
                                    helpText: isRunning
                                        ? "切换到 \(AppTheme.modelTitle(model)) 并唤醒 \(selectedClient.appName)（不重启）"
                                        : "切换到 \(AppTheme.modelTitle(model)) 并启动 \(selectedClient.appName)"
                                ) {
                                    var choice = provider
                                    choice.model = model
                                    choice.effort = currentEffort
                                    controller.applyAndOpen(choice, for: selectedClient)
                                }

                                if selectedClient == .codex && isRunning {
                                    rowIconActionButton(
                                        key: "\(actionKey)-restart",
                                        systemImage: "arrow.clockwise",
                                        helpText: "切换到 \(AppTheme.modelTitle(model)) 并重启 ChatGPT 生效"
                                    ) {
                                        var choice = provider
                                        choice.model = model
                                        choice.effort = currentEffort
                                        controller.applyAndRestartCodex(choice)
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle()
                    .fill(AppTheme.hairline)
                    .frame(height: 1)

                effortSelectorStrip(
                    for: provider,
                    selectedEffort: currentEffort,
                    isProviderActive: isProviderActive
                )
            }
            .background(AppTheme.surfacePrimary)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(AppTheme.hairline, lineWidth: 1)
            )
            .shadow(color: AppTheme.cardShadow, radius: 2, x: 0, y: 1)
        }
    }

    private func effortSelectorStrip(
        for provider: Provider,
        selectedEffort: String,
        isProviderActive: Bool
    ) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 4.5) {
                Image(systemName: "gauge.with.needle")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isProviderActive ? accentText : AppTheme.textTertiary)
                Text("推理强度")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppTheme.textSecondary)
            }

            Spacer(minLength: 4)

            HStack(spacing: 2) {
                ForEach(provider.efforts, id: \.self) { effort in
                    let isSelected = selectedEffort == effort
                    let key = "effort-\(provider.id.uuidString)-\(effort)"
                    let isHovered = hoveredControl == key && !isSelected

                    Button {
                        controller.changeEffort(effort, for: provider, client: selectedClient)
                    } label: {
                        Text(AppTheme.effortShortLabel(effort))
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(
                                isSelected
                                    ? (isProviderActive ? Color.white : AppTheme.textPrimary)
                                    : (isHovered ? AppTheme.textPrimary : AppTheme.textSecondary)
                            )
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                        .fill(isProviderActive ? accentFill : AppTheme.segmentedActivePill)
                                        .shadow(color: AppTheme.cardShadow, radius: 1, x: 0, y: 0.5)
                                } else if isHovered {
                                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                        .fill(AppTheme.surfaceHover)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { inside in
                        hoveredControl = inside ? key : (hoveredControl == key ? nil : hoveredControl)
                    }
                    .help("\(AppTheme.effortLabel(effort))：\(AppTheme.effortDescription(effort))")
                }
            }
            .padding(2)
            .background(AppTheme.segmentedTrack, in: RoundedRectangle(cornerRadius: 7.5, style: .continuous))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(AppTheme.surfaceSecondary.opacity(0.45))
    }

    private func modelChoices(for provider: Provider) -> [String] {
        let presets = provider.presetModels
        if presets.isEmpty {
            return [provider.model]
        }
        if presets.contains(provider.model) {
            return presets
        }
        return [provider.model] + presets
    }

    private func engineRow<Action: View>(
        id: String,
        title: String,
        subtitle: String,
        subtitleMonospaced: Bool,
        badge: String?,
        icon: String,
        selected: Bool,
        monochromeActive: Bool,
        @ViewBuilder trailing: () -> Action
    ) -> some View {
        let isHovered = hoveredRow == id
        let rowFill: Color = {
            if selected {
                return monochromeActive ? AppTheme.surfaceSecondary : accentSoft
            }
            return isHovered ? AppTheme.surfaceHover : .clear
        }()
        let iconTileFill: Color = {
            if selected {
                return monochromeActive ? AppTheme.textPrimary : accentFill
            }
            return AppTheme.surfaceSecondary
        }()
        let iconGlyphColor: Color = {
            if selected {
                return monochromeActive ? AppTheme.surfacePrimary : .white
            }
            return AppTheme.textSecondary
        }()

        return HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                    .fill(iconTileFill)
                    .frame(width: 30, height: 30)
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(iconGlyphColor)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5.5) {
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)
                    if let badge {
                        CapabilityBadge(text: badge)
                    }
                }
                Text(subtitle)
                    .font(.system(size: 10.5, design: subtitleMonospaced ? .monospaced : .default))
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            trailing()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8.5)
        .background(rowFill)
        .onHover { inside in
            hoveredRow = inside ? id : (hoveredRow == id ? nil : hoveredRow)
        }
    }

    private func rowActionButton(
        key: String,
        title: String,
        systemImage: String?,
        prominent: Bool,
        monochrome: Bool,
        helpText: String,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = hoveredControl == key
        let backgroundFill: Color = {
            if prominent {
                let base = monochrome ? AppTheme.textPrimary : accentFill
                return isHovered ? base.opacity(0.88) : base
            }
            if isHovered {
                return monochrome ? AppTheme.surfaceHover : accentSoft
            }
            return AppTheme.surfacePrimary
        }()
        let foregroundColor: Color = {
            if prominent {
                return monochrome ? AppTheme.surfacePrimary : .white
            }
            return (isHovered && !monochrome) ? accentText : AppTheme.textPrimary
        }()
        let borderColor: Color = {
            if prominent { return .clear }
            return (isHovered && !monochrome) ? accentBorder : AppTheme.hairlineStrong
        }()

        return Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 9.5)
            .padding(.vertical, 5)
            .background(backgroundFill, in: Capsule())
            .overlay(
                Capsule().strokeBorder(borderColor, lineWidth: prominent ? 0 : 0.85)
            )
            .shadow(color: prominent ? AppTheme.cardShadow : .clear, radius: 1.5, x: 0, y: 1)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { inside in
            hoveredControl = inside ? key : (hoveredControl == key ? nil : hoveredControl)
        }
        .help(helpText)
    }

    private func rowIconActionButton(
        key: String,
        systemImage: String,
        helpText: String,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = hoveredControl == key

        return Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(isHovered ? accentText : AppTheme.textSecondary)
                .frame(width: 24, height: 24)
                .background(isHovered ? accentSoft : AppTheme.surfacePrimary, in: Circle())
                .overlay(
                    Circle().strokeBorder(isHovered ? accentBorder : AppTheme.hairlineStrong, lineWidth: 0.85)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { inside in
            hoveredControl = inside ? key : (hoveredControl == key ? nil : hoveredControl)
        }
        .help(helpText)
    }

    private var emptyProviderCard: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(accentFill)
                    .frame(width: 36, height: 36)
                BrandIcon(.forClient(selectedClient), size: 19)
                    .foregroundStyle(.white)
            }
            Text(selectedClient == .claude ? "尚未配置支持 Claude 的服务商" : "尚未添加任何服务商")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(AppTheme.textPrimary)
            Text(selectedClient == .claude
                 ? "配置 DeepSeek、Kimi、通义千问、智谱 GLM 或火山方舟等双端服务商后，即可同步切换 Claude Code 与 ChatGPT Codex 核心。"
                 : "添加内置双端服务商，或支持 Responses API 的自定义服务商开始切换。")
                .font(.system(size: 11))
                .foregroundStyle(AppTheme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                openSettingsWindow()
            } label: {
                Label("配置服务商", systemImage: "plus.circle.fill")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .padding(.top, 2)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(AppTheme.surfacePrimary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(AppTheme.hairline, lineWidth: 1)
        )
        .shadow(color: AppTheme.cardShadow, radius: 2, x: 0, y: 1)
    }

    // MARK: - Contextual Quick Actions

    @ViewBuilder
    private var quickActions: some View {
        let otherClient: AIClient = selectedClient == .codex ? .claude : .codex
        let activeCurrent = controller.active(for: selectedClient)
        let activeOther = controller.active(for: otherClient)
        let canSyncOther: Bool = {
            guard let activeCurrent, activeCurrent.supportsClaude else { return false }
            return activeOther?.id != activeCurrent.id || activeOther?.model != activeCurrent.model
        }()

        if let activeCurrent, canSyncOther {
            let otherText = AppTheme.accentText(for: otherClient)
            let isHovered = hoveredControl == "sync-other"
            Button {
                controller.syncBoth(to: activeCurrent)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(otherText)
                    Text("同步到 \(otherClient.title)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(AppTheme.textPrimary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7.5)
                .background(
                    isHovered ? AppTheme.surfaceHover : AppTheme.surfacePrimary,
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(AppTheme.hairline, lineWidth: 1)
                )
                .shadow(color: AppTheme.cardShadow, radius: 1.5, x: 0, y: 1)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { inside in
                hoveredControl = inside ? "sync-other" : (hoveredControl == "sync-other" ? nil : hoveredControl)
            }
        }
    }

    // MARK: - Feedback Banner

    @ViewBuilder
    private var feedbackBanner: some View {
        let persistentProblem = controller.clientProblem(for: selectedClient)
        let transientProblem = persistentProblem == nil ? controller.problem : nil
        let errorText = persistentProblem ?? transientProblem
        if let text = errorText ?? controller.message {
            let isError = errorText != nil
            let isDismissible = persistentProblem == nil
            let showRestartAction = !isError && selectedClient == .codex && controller.codexNeedsRestart && controller.codexRunning
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(isError ? AppTheme.warningFill : AppTheme.successFill)
                Text(text)
                    .font(.system(size: 11.5))
                    .foregroundStyle(AppTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if showRestartAction {
                    rowActionButton(
                        key: "banner-restart-codex",
                        title: "重启生效",
                        systemImage: "arrow.clockwise",
                        prominent: true,
                        monochrome: false,
                        helpText: "重启 ChatGPT 以立即加载新的模型或配置"
                    ) {
                        controller.restartCodex()
                    }
                }
                if isDismissible {
                    Button {
                        if isError {
                            controller.problem = nil
                        } else {
                            controller.dismissFeedback()
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(AppTheme.textTertiary)
                            .frame(width: 18, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(showRestartAction && controller.codexHasPendingEffortRevert ? "取消更改并恢复原推理强度" : "关闭提示")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                isError ? AppTheme.warningSoftSurface : AppTheme.surfacePrimary,
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isError ? AppTheme.warningFill.opacity(0.3) : AppTheme.hairline, lineWidth: 1)
            )
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 10) {
            let manageHovered = hoveredControl == "manage"
            Button(action: openSettingsWindow) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(manageHovered ? AppTheme.textPrimary : AppTheme.textSecondary)
                    .frame(width: 28, height: 26)
                    .background(
                        manageHovered ? AppTheme.surfaceHover : .clear,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { inside in
                hoveredControl = inside ? "manage" : (hoveredControl == "manage" ? nil : hoveredControl)
            }
            .help("设置")
            .accessibilityLabel("设置")

            Spacer()

            Toggle(isOn: Binding(get: { startsOnLogin }, set: setLoginItem)) {
                Text("登录自启")
                    .font(.system(size: 11.5))
                    .foregroundStyle(AppTheme.textSecondary)
            }
            .toggleStyle(.switch)
            .controlSize(.mini)

            Rectangle()
                .fill(AppTheme.hairline)
                .frame(width: 1, height: 14)

            let quitHovered = hoveredControl == "quit"
            Button {
                NSApp.terminate(nil)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "power")
                        .font(.system(size: 11, weight: .medium))
                    Text("退出")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .foregroundStyle(quitHovered ? AppTheme.textPrimary : AppTheme.textSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(
                    quitHovered ? AppTheme.surfaceHover : .clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { inside in
                hoveredControl = inside ? "quit" : (hoveredControl == "quit" ? nil : hoveredControl)
            }
            .keyboardShortcut("q", modifiers: .command)
            .help("退出 AI Switcher (⌘Q)")
        }
    }

    private func openSettingsWindow() {
        NSApp.activate(ignoringOtherApps: true)
        openSettings()
    }

    private func openSponsorWindow() {
        SponsorWindowController.shared.show()
    }

    private func setLoginItem(_ enable: Bool) {
        do {
            if enable { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            controller.problem = error.localizedDescription
        }
        startsOnLogin = SMAppService.mainApp.status == .enabled
    }
}
