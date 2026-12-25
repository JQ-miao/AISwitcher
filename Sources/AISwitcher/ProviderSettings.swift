import AppKit
import SwiftUI
import SwitcherKit

private struct CheckStatus: Equatable {
    enum State: Equatable {
        case idle
        case checking
        case passed
        case failed(String)
    }
    var codex: State = .idle
    var claude: State = .idle
}

struct ProviderSettings: View {
    @ObservedObject var controller: SwitchController
    @State private var draft = Provider()
    @State private var selectedPreset: ProviderPreset? = .deepseek
    @State private var input = ""
    @State private var revealKey = false
    @State private var revealedStoredKey: String?
    @State private var models: [String] = []
    @State private var working = false
    @State private var checkStatus = CheckStatus()
    @State private var failure: String?
    @State private var notice: String?
    @State private var pendingDeletion: Provider?
    @State private var hoveredProviderID: UUID?
    @State private var hoveredPreset: ProviderPreset?

    private var existing: Bool { controller.profiles.contains { $0.id == draft.id } }
    private var isCustomDraft: Bool { !existing && selectedPreset == nil }
    private var activeClients: [AIClient] { controller.activeClients(for: draft.id) }
    private var isLocked: Bool { !activeClients.isEmpty }
    private var customProfiles: [Provider] { controller.profiles.filter { $0.preset == nil } }

    private func savedProfiles(for preset: ProviderPreset) -> [Provider] {
        controller.profiles.filter { $0.preset == preset }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            detailPane
        }
        .frame(width: 800, height: 600)
        .disabled(working || controller.busy)
        .tint(AppTheme.codexAccentFill)
        .onAppear {
            controller.refresh()
            if let initial = controller.codexActive ?? controller.claudeActive ?? controller.profiles.first {
                edit(initial)
            } else {
                editPreset(.deepseek)
            }
        }
        .onChange(of: controller.codexActive) { previous, next in
            syncSelectionAfterChange(previous: previous, next: next)
        }
        .onChange(of: controller.claudeActive) { previous, next in
            syncSelectionAfterChange(previous: previous, next: next)
        }
        .onDisappear {
            input = ""
            revealKey = false
            revealedStoredKey = nil
        }
        .onChange(of: draft.baseURL) {
            models = []
            checkStatus = CheckStatus()
            if !draft.efforts.contains(draft.effort) {
                draft.effort = draft.preset?.defaultEffort ?? "high"
            }
            if draft.isDeepSeek && !draft.presetModels.contains(draft.model) {
                draft.model = "deepseek-flash"
            }
        }
        .onChange(of: draft) {
            if !working {
                notice = nil
                failure = nil
            }
        }
        .onChange(of: input) {
            if !input.isEmpty {
                notice = nil
                failure = nil
            }
        }
        .alert(
            "删除「\(pendingDeletion?.name ?? "")」及其钥匙串密钥？",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            )
        ) {
            Button("取消", role: .cancel) {
                pendingDeletion = nil
            }
            Button("删除", role: .destructive) {
                if let target = pendingDeletion {
                    pendingDeletion = nil
                    deleteProvider(target)
                }
            }
        }
    }

    private func syncSelectionAfterChange(previous: Provider?, next: Provider?) {
        if let next, next.id == draft.id {
            edit(next)
        } else if let previous, previous.id == draft.id,
                  let saved = controller.profiles.first(where: { $0.id == previous.id }) {
            edit(saved)
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("客户端状态")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppTheme.textSecondary)
                    .padding(.horizontal, 4)

                ForEach(AIClient.allCases) { client in
                    sidebarClientStatus(for: client)
                }
            }

            Rectangle()
                .fill(AppTheme.hairline)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("服务商")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppTheme.textSecondary)
                    Spacer()
                    Text("\(controller.profiles.count) 已配置")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(AppTheme.textTertiary)
                }
                .padding(.horizontal, 4)

                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(ProviderPreset.allCases) { preset in
                            let saved = savedProfiles(for: preset)
                            if saved.isEmpty {
                                sidebarPresetRow(preset)
                            } else {
                                ForEach(saved) { provider in
                                    sidebarProviderRow(provider)
                                }
                            }
                        }
                        ForEach(customProfiles) { provider in
                            sidebarProviderRow(provider)
                        }
                        if isCustomDraft {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.pencil")
                                    .foregroundStyle(AppTheme.codexAccentText)
                                Text(draft.name.isEmpty ? "新自定义服务商" : draft.name)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Button {
                                    discardDraft()
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(AppTheme.textSecondary)
                                        .frame(width: 18, height: 18)
                                        .background(AppTheme.surfaceSecondary, in: Circle())
                                }
                                .buttonStyle(.plain)
                                .help("放弃新建自定义服务商")
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(AppTheme.codexSoftSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(AppTheme.codexBorder, lineWidth: 0.8)
                            )
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            Rectangle()
                .fill(AppTheme.hairline)
                .frame(height: 1)

            Menu {
                Button {
                    startCustomDraft()
                } label: {
                    Label("自定义服务商（仅 ChatGPT Codex）", systemImage: "network")
                }
            } label: {
                Label("添加服务商", systemImage: "plus")
                    .font(.system(size: 12, weight: .medium))
                    .frame(maxWidth: .infinity)
            }
            .menuStyle(.borderedButton)

            Button {
                SponsorWindowController.shared.show()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(red: 0.90, green: 0.28, blue: 0.38))
                    Text("赞助作者")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(AppTheme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(AppTheme.surfaceSecondary, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(AppTheme.hairline, lineWidth: 0.8)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("请作者喝杯咖啡，支持 AI Switcher 持续维护")
        }
        .padding(14)
        .frame(width: 234)
        .background(AppTheme.sidebarBackdrop)
    }

    private func sidebarClientStatus(for client: AIClient) -> some View {
        let active = controller.active(for: client)
        let canRestore = controller.canRestore(for: client)
        let clientFill = AppTheme.accentFill(for: client)

        return HStack(spacing: 8) {
            BrandIcon(.forClient(client), size: 13.5)
                .foregroundStyle(canRestore ? AppTheme.accentText(for: client) : AppTheme.textSecondary)
            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(client.fullTitle)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                    Circle()
                        .fill(canRestore ? clientFill : AppTheme.textTertiary.opacity(0.4))
                        .frame(width: 6, height: 6)
                }
                Text(active.map { AppTheme.modelSubtitle($0.model, client: client) } ?? "原始配置")
                    .font(.system(size: 10, design: active != nil ? .monospaced : .default))
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 2)
            if canRestore {
                Button {
                    controller.activate(nil, for: client)
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(AppTheme.textSecondary)
                        .frame(width: 22, height: 22)
                        .background(AppTheme.surfaceSecondary, in: Circle())
                }
                .buttonStyle(.plain)
                .help("恢复 \(client.fullTitle) 原始配置")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7.5)
        .background(AppTheme.surfacePrimary, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(AppTheme.hairline, lineWidth: 1)
        )
        .shadow(color: AppTheme.cardShadow, radius: 1.5, x: 0, y: 1)
    }

    private func sidebarPresetRow(_ preset: ProviderPreset) -> some View {
        let selected = !existing && selectedPreset == preset
        let isHovered = hoveredPreset == preset
        let mark = BrandMark.forPreset(preset)

        return Button {
            editPreset(preset)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    BrandIcon(mark, size: 14)
                        .foregroundStyle(mark.brandColor.opacity(selected ? 1.0 : 0.78))
                    Text(preset.displayName)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Text("未配置")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(AppTheme.textTertiary)
                }
                HStack(spacing: 4) {
                    CapabilityBadge(
                        text: "Codex",
                        foreground: AppTheme.accentText(for: .codex),
                        background: AppTheme.accentSoftSurface(for: .codex)
                    )
                    CapabilityBadge(
                        text: "Claude",
                        foreground: AppTheme.accentText(for: .claude),
                        background: AppTheme.accentSoftSurface(for: .claude)
                    )
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .fill(selected ? AppTheme.accentSoftSurface(for: .codex) : (isHovered ? AppTheme.surfaceHover : .clear))
            )
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .strokeBorder(AppTheme.accentBorder(for: .codex), lineWidth: 0.8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            hoveredPreset = inside ? preset : (hoveredPreset == preset ? nil : hoveredPreset)
        }
        .help("点击配置 \(preset.menuSubtitle)")
    }

    private func sidebarProviderRow(_ provider: Provider) -> some View {
        let selected = existing && draft.id == provider.id
        let clients = controller.activeClients(for: provider.id)
        let isHovered = hoveredProviderID == provider.id
        let canDelete = clients.isEmpty

        return Button {
            let live = controller.codexActive?.id == provider.id
                ? (controller.codexActive ?? provider)
                : (controller.claudeActive?.id == provider.id ? (controller.claudeActive ?? provider) : provider)
            edit(live)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    ProviderBrandIcon(provider, size: 14)
                        .foregroundStyle(BrandMark.forProvider(provider)?.brandColor ?? (selected ? AppTheme.codexAccentText : AppTheme.textSecondary))
                    Text(provider.name)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    if !(isHovered && canDelete) {
                        HStack(spacing: 4) {
                            ForEach(clients) { client in
                                Circle()
                                    .fill(AppTheme.accentFill(for: client))
                                    .frame(width: 7, height: 7)
                            }
                        }
                    }
                }
                HStack(spacing: 4) {
                    CapabilityBadge(
                        text: "Codex",
                        foreground: AppTheme.accentText(for: .codex),
                        background: AppTheme.accentSoftSurface(for: .codex)
                    )
                    if provider.supportsClaude {
                        CapabilityBadge(
                            text: "Claude",
                            foreground: AppTheme.accentText(for: .claude),
                            background: AppTheme.accentSoftSurface(for: .claude)
                        )
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .fill(selected ? AppTheme.accentSoftSurface(for: .codex) : (isHovered ? AppTheme.surfaceHover : .clear))
            )
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .strokeBorder(AppTheme.accentBorder(for: .codex), lineWidth: 0.8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            if isHovered && canDelete {
                Button {
                    pendingDeletion = provider
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(AppTheme.errorText)
                        .frame(width: 22, height: 22)
                        .background(AppTheme.errorSoftSurface, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
                .padding(.trailing, 7)
                .help("删除「\(provider.name)」")
            }
        }
        .onHover { inside in
            hoveredProviderID = inside ? provider.id : (hoveredProviderID == provider.id ? nil : hoveredProviderID)
        }
        .contextMenu {
            if canDelete {
                Button(role: .destructive) {
                    pendingDeletion = provider
                } label: {
                    Label("删除服务商", systemImage: "trash")
                }
            } else {
                Button("使用中，请先恢复原始配置后再删除") {}
                    .disabled(true)
            }
        }
        .help(provider.name)
    }

    // MARK: - Detail Pane

    private var detailPane: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    detailHeader
                    if isLocked { activeLockBanner }
                    connectionCard
                    modelCard
                    verificationCard
                    statusMessageBanner
                }
                .padding(22)
            }
            .background(AppTheme.settingsCanvas)

            Rectangle()
                .fill(AppTheme.hairline)
                .frame(height: 1)
            bottomActionBar
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
                .background(AppTheme.surfacePrimary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var detailHeader: some View {
        HStack(spacing: 12) {
            ZStack {
                let heroFill = AppTheme.heroFill(for: draft)
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [heroFill, heroFill.opacity(0.84)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 42, height: 42)
                    .shadow(color: AppTheme.cardShadow, radius: 3, x: 0, y: 1.5)
                ProviderBrandIcon(draft, size: 22)
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(detailTitle)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(AppTheme.textPrimary)
                    if !existing && selectedPreset != nil {
                        CapabilityBadge(text: "未配置 API Key")
                    }
                }
                HStack(spacing: 6) {
                    CapabilityBadge(
                        text: "ChatGPT · Responses API",
                        foreground: AppTheme.accentText(for: .codex),
                        background: AppTheme.accentSoftSurface(for: .codex)
                    )
                    if draft.supportsClaude {
                        CapabilityBadge(
                            text: "Claude · Anthropic API",
                            foreground: AppTheme.accentText(for: .claude),
                            background: AppTheme.accentSoftSurface(for: .claude)
                        )
                    } else {
                        CapabilityBadge(text: "仅支持 ChatGPT Codex")
                    }
                }
            }
            Spacer()
        }
    }

    private var activeLockBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(AppTheme.codexAccentText)
                Text("正在被 \(activeClients.map(\.fullTitle).joined(separator: " 与 ")) 使用")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                Spacer()
            }
            Text("更换 API Key 可直接在下方输入或粘贴并点「更新密钥」，无需恢复配置；修改服务地址或删除前请先恢复对应客户端。")
                .font(.system(size: 11))
                .foregroundStyle(AppTheme.textSecondary)
            HStack(spacing: 8) {
                ForEach(activeClients) { client in
                    Button("恢复 \(client.fullTitle)") {
                        controller.activate(nil, for: client)
                    }
                    .controlSize(.small)
                }
                if activeClients.count == 2 {
                    Button("全部恢复") {
                        controller.restoreAll()
                    }
                    .controlSize(.small)
                    .help("同时恢复 ChatGPT · Codex 与 Claude · Code 的原始配置")
                }
            }
        }
        .padding(12)
        .background(AppTheme.accentSoftSurface(for: .codex), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(AppTheme.accentBorder(for: .codex), lineWidth: 1)
        )
    }

    private var connectionCard: some View {
        sectionCard(title: "连接配置", subtitle: "密钥加密保存在 macOS 钥匙串，不写入配置文件；支持随时直接更换") {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    Text("名称")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 72, alignment: .leading)
                    TextField("例如 \(draft.preset?.displayName ?? "DeepSeek")", text: $draft.name)
                        .disabled(isLocked)
                }
                GridRow {
                    Text("Base URL")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 6) {
                        TextField(draft.preset?.defaultBaseURL ?? "https://api.deepseek.com", text: $draft.baseURL)
                            .disabled(isLocked)
                        if let options = draft.preset?.endpointOptions, !options.isEmpty {
                            HStack(spacing: 5) {
                                ForEach(options) { option in
                                    let isSelected = draft.normalizedBaseURL == option.baseURL
                                    Button {
                                        let previousPresets = draft.presetModels
                                        draft.baseURL = option.baseURL
                                        if draft.model.isEmpty || (previousPresets.contains(draft.model) && !draft.presetModels.contains(draft.model)) {
                                            draft.model = option.defaultModel
                                        }
                                    } label: {
                                        Text(option.label)
                                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                                            .lineLimit(1)
                                            .foregroundStyle(isSelected ? AppTheme.codexAccentText : AppTheme.textSecondary)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(
                                                isSelected ? AppTheme.codexSoftSurface : AppTheme.surfaceSecondary,
                                                in: Capsule()
                                            )
                                            .overlay(
                                                Capsule().strokeBorder(
                                                    isSelected ? AppTheme.codexBorder : AppTheme.hairline,
                                                    lineWidth: 0.75
                                                )
                                            )
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(isLocked)
                                }
                            }
                        }
                        if let claudeEndpoint = try? draft.claudeEndpoint() {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(AppTheme.claudeAccentText)
                                Text("Claude 自动映射：\(claudeEndpoint)")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(AppTheme.textSecondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                    }
                }
                GridRow {
                    Text("API Key")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Group {
                                if revealKey {
                                    TextField(
                                        existing ? "输入新 API Key（留空保持原密钥）" : "输入或粘贴 API Key",
                                        text: Binding(
                                            get: { input.isEmpty ? (revealedStoredKey ?? "") : input },
                                            set: { newValue in
                                                if input.isEmpty, let stored = revealedStoredKey, newValue == stored {
                                                    return
                                                }
                                                revealedStoredKey = nil
                                                input = newValue
                                            }
                                        )
                                    )
                                    .font(.system(size: 12, design: .monospaced))
                                } else {
                                    SecureField(existing ? "已存入钥匙串，输入新 Key 可直接替换" : "输入或粘贴 API Key", text: $input)
                                }
                            }
                            .textFieldStyle(.roundedBorder)
                            .onSubmit {
                                if existing && !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    updateAPIKeyInPlace()
                                }
                            }

                            Button {
                                toggleRevealKey()
                            } label: {
                                Image(systemName: revealKey ? "eye.slash" : "eye")
                                    .frame(width: 18)
                            }
                            .help(revealKey ? "隐藏 API Key" : (existing && input.isEmpty ? "从钥匙串读取并显示当前 API Key" : "显示 API Key"))

                            Button("粘贴") {
                                pasteKeyFromClipboard()
                            }
                            .help("从剪贴板粘贴 API Key（自动清除首尾空白）")

                            if existing {
                                Button("更新密钥") {
                                    updateAPIKeyInPlace()
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                .help("直接替换钥匙串中的 API Key，无需恢复配置或重启")
                            }
                        }

                        if existing {
                            Text("已保存的服务商可直接粘贴新密钥并点击「更新密钥」，ChatGPT 与 Claude 下次请求即生效。")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .textFieldStyle(.roundedBorder)
        }
    }

    private var modelCard: some View {
        sectionCard(title: "模型与推理强度", subtitle: "切换后仍可在菜单栏随时切换模型与推理强度") {
            VStack(alignment: .leading, spacing: 14) {
                if !draft.presetModels.isEmpty {
                    HStack(spacing: 10) {
                        ForEach(draft.presetModels, id: \.self) { model in
                            presetModelCard(model)
                        }
                    }
                    .disabled(isLocked)
                }

                if draft.allowsCustomModel {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text("模型 ID")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 72, alignment: .leading)
                            TextField("输入模型 ID", text: $draft.model)
                                .textFieldStyle(.roundedBorder)
                            Menu {
                                ForEach(models, id: \.self) { model in
                                    Button(model) { draft.model = model }
                                }
                            } label: {
                                Image(systemName: "chevron.down")
                            }
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .disabled(models.isEmpty)
                            .help("从已拉取列表选择模型")

                            Button {
                                fetchModels()
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                            .help("从服务商拉取 /models 列表")
                        }
                        .disabled(isLocked)

                        if draft.preset != nil {
                            Text(AppTheme.customModelHint(for: draft.preset))
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .padding(.leading, 80)
                        }
                    }
                }

                if draft.supportsClaude && !draft.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack(spacing: 12) {
                        HStack(spacing: 4.5) {
                            BrandIcon(.openai, size: 11.5)
                                .foregroundStyle(AppTheme.codexAccentText)
                            Text("Codex：\(draft.model)")
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                        .font(.system(size: 10.5, design: .monospaced))
                        if let claudeModel = try? draft.claudeCodeModel() {
                            HStack(spacing: 4.5) {
                                BrandIcon(.claude, size: 11.5)
                                    .foregroundStyle(AppTheme.claudeAccentText)
                                Text("Claude：\(claudeModel)")
                                    .foregroundStyle(AppTheme.textSecondary)
                            }
                            .font(.system(size: 10.5, design: .monospaced))
                        }
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("推理强度")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 72, alignment: .leading)
                        Picker("推理强度", selection: $draft.effort) {
                            ForEach(draft.efforts, id: \.self) { effort in
                                Text(AppTheme.effortLabel(effort)).tag(effort)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .disabled(isLocked)
                    }
                    Text(AppTheme.effortDescription(draft.effort))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 86)
                }
            }
        }
    }

    private func presetModelCard(_ model: String) -> some View {
        let selected = draft.model == model
        let isFlagship = AppTheme.isFlagshipModel(model)
        let client: AIClient = isFlagship ? .claude : .codex
        let accentFill = AppTheme.accentFill(for: client)
        let accentText = AppTheme.accentText(for: client)
        let accentSoft = AppTheme.accentSoftSurface(for: client)
        let accentBorder = AppTheme.accentBorder(for: client)

        return Button {
            draft.model = model
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(selected ? accentFill : AppTheme.surfaceSecondary)
                            .frame(width: 28, height: 28)
                        Image(systemName: AppTheme.modelIcon(model))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(selected ? .white : AppTheme.textSecondary)
                    }
                    Text(AppTheme.modelTitle(model))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(accentText)
                    }
                }
                Text(AppTheme.modelSummary(model))
                    .font(.system(size: 11))
                    .foregroundStyle(AppTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppTheme.surfacePrimary)
                    if selected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(accentSoft)
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(selected ? accentBorder : AppTheme.hairline, lineWidth: selected ? 1.2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var verificationCard: some View {
        sectionCard(title: "连通性测试", subtitle: "发送一次极短测试请求验证协议与密钥（可能产生极少量费用）") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        runConnectionTests()
                    } label: {
                        Label(draft.supportsClaude ? "同时测试 ChatGPT 与 Claude 接口" : "测试 Responses API 连接",
                              systemImage: "network.badge.shield.half.filled")
                    }
                    .controlSize(.regular)

                    if working {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Spacer()
                }

                if checkStatus.codex != .idle || checkStatus.claude != .idle {
                    HStack(spacing: 8) {
                        protocolStatusChip("ChatGPT · Responses", state: checkStatus.codex, client: .codex)
                        if draft.supportsClaude {
                            protocolStatusChip("Claude · Anthropic", state: checkStatus.claude, client: .claude)
                        }
                    }
                }
            }
        }
    }

    private func protocolStatusChip(_ title: String, state: CheckStatus.State, client: AIClient) -> some View {
        switch state {
        case .idle:
            return StatusPill("\(title)：未测试", foreground: AppTheme.textSecondary, background: AppTheme.surfaceSecondary)
        case .checking:
            return StatusPill(
                "\(title)：测试中…",
                foreground: AppTheme.accentText(for: client),
                background: AppTheme.accentSoftSurface(for: client),
                systemImage: "hourglass"
            )
        case .passed:
            return StatusPill(
                "\(title)：可用",
                foreground: AppTheme.successText,
                background: AppTheme.successSoftSurface,
                systemImage: "checkmark.circle.fill"
            )
        case .failed:
            return StatusPill(
                "\(title)：失败",
                foreground: AppTheme.errorText,
                background: AppTheme.errorSoftSurface,
                systemImage: "xmark.circle.fill"
            )
        }
    }

    @ViewBuilder
    private var statusMessageBanner: some View {
        if let text = failure ?? notice ?? controller.problem {
            let isError = failure != nil || controller.problem != nil
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(isError ? AppTheme.errorFill : AppTheme.successFill)
                    .padding(.top, 1)
                Text(text)
                    .font(.system(size: 12))
                    .foregroundStyle(isError ? AppTheme.errorText : AppTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(11)
            .background(
                isError ? AppTheme.errorSoftSurface : AppTheme.successSoftSurface,
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        (isError ? AppTheme.errorFill : AppTheme.successFill).opacity(0.25),
                        lineWidth: 0.8
                    )
            )
        }
    }

    private var bottomActionBar: some View {
        HStack(spacing: 10) {
            if existing {
                Button(role: .destructive) {
                    pendingDeletion = draft
                } label: {
                    Label("删除", systemImage: "trash")
                }
                .disabled(isLocked)
                .help(isLocked ? "正在被客户端使用，请先恢复原始配置后再删除" : "删除服务商及其钥匙串密钥")
            } else if isCustomDraft {
                Button("取消") {
                    discardDraft()
                }
                .keyboardShortcut(.cancelAction)
                .help("放弃新建自定义服务商")
            }

            Spacer()

            if isLocked {
                if draft.supportsClaude && controller.claudeActive?.id != draft.id {
                    Button("同时切到 Claude") {
                        controller.activate(draft, for: .claude)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppTheme.claudeAccentFill)
                }
                if controller.codexActive?.id != draft.id {
                    Button("同时切到 ChatGPT") {
                        controller.activate(draft, for: .codex)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppTheme.codexAccentFill)
                }
                Label("配置生效中", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(AppTheme.codexAccentText)
            } else {
                Button("保存") {
                    save(action: .none)
                }

                if draft.supportsClaude {
                    Button("切到 ChatGPT") {
                        save(action: .single(.codex))
                    }
                    Button("切到 Claude") {
                        save(action: .single(.claude))
                    }
                    Button("全部切换") {
                        save(action: .both)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .help("同时将 ChatGPT · Codex 与 Claude · Code 切换到此服务商")
                } else {
                    Button("保存并切到 ChatGPT") {
                        save(action: .single(.codex))
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
    }

    private func sectionCard<Content: View>(title: String, subtitle: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(AppTheme.textSecondary)
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.surfacePrimary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(AppTheme.hairline, lineWidth: 1)
        )
        .shadow(color: AppTheme.cardShadow, radius: 2, x: 0, y: 1)
    }

    // MARK: - Actions

    private enum SaveAction {
        case none
        case single(AIClient)
        case both
    }

    private var detailTitle: String {
        if existing {
            return draft.name.isEmpty ? "服务商设置" : draft.name
        }
        if let preset = selectedPreset {
            return draft.name.isEmpty ? preset.displayName : draft.name
        }
        return "添加自定义服务商"
    }

    private func edit(_ profile: Provider) {
        selectedPreset = nil
        draft = profile
        input = ""
        revealKey = false
        revealedStoredKey = nil
        models = []
        checkStatus = CheckStatus()
        failure = nil
        notice = nil
    }

    private func editPreset(_ preset: ProviderPreset) {
        selectedPreset = preset
        draft = Provider.preset(preset)
        input = ""
        revealKey = false
        revealedStoredKey = nil
        models = []
        checkStatus = CheckStatus()
        failure = nil
        notice = nil
    }

    private func startCustomDraft() {
        var provider = Provider()
        provider.name = ""
        provider.baseURL = ""
        provider.model = ""
        edit(provider)
    }

    private func discardDraft() {
        if let fallback = controller.codexActive ?? controller.claudeActive ?? controller.profiles.first {
            edit(fallback)
        } else {
            editPreset(.deepseek)
        }
    }

    private func deleteProvider(_ target: Provider) {
        do {
            try controller.store.delete(target.id)
            controller.refresh()
            if draft.id == target.id {
                if let preset = target.preset, savedProfiles(for: preset).isEmpty {
                    editPreset(preset)
                } else if let fallback = controller.codexActive ?? controller.claudeActive ?? controller.profiles.first {
                    edit(fallback)
                } else {
                    editPreset(.deepseek)
                }
            }
            notice = "已删除服务商「\(target.name)」。"
        } catch {
            failure = error.localizedDescription
        }
    }

    private func toggleRevealKey() {
        if revealKey {
            revealKey = false
            revealedStoredKey = nil
            return
        }
        if existing && input.isEmpty {
            do {
                revealedStoredKey = try controller.store.storedKey(for: draft.id)
                revealKey = true
                failure = nil
            } catch {
                revealedStoredKey = nil
                revealKey = false
                failure = error.localizedDescription
            }
        } else {
            revealKey = true
        }
    }

    private func pasteKeyFromClipboard() {
        guard let raw = NSPasteboard.general.string(forType: .string) else {
            failure = "剪贴板中没有文本内容。"
            return
        }
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            failure = "剪贴板中的内容为空。"
            return
        }
        revealedStoredKey = nil
        input = cleaned
        failure = nil
        notice = existing ? "已从剪贴板填入密钥，点击「更新密钥」即可生效，或先点击下方测试连接。" : "已从剪贴板填入 API Key。"
    }

    private func updateAPIKeyInPlace() {
        do {
            try controller.store.updateKey(for: draft.id, input: input)
            input = ""
            revealKey = false
            revealedStoredKey = nil
            failure = nil
            notice = "钥匙串中的 API Key 已更新，ChatGPT 与 Claude 无需重新切换，下次请求即生效。"
        } catch {
            failure = error.localizedDescription
        }
    }

    private func save(action: SaveAction) {
        do {
            let saved = try controller.store.save(draft, input: input)
            controller.refresh()
            edit(saved)
            switch action {
            case .none:
                notice = "配置已保存。"
            case .single(let client):
                controller.activate(saved, for: client)
            case .both:
                controller.syncBoth(to: saved)
            }
        } catch {
            failure = error.localizedDescription
        }
    }

    private func fetchModels() {
        working = true
        failure = nil
        notice = nil
        Task {
            defer { working = false }
            do {
                var profile = draft
                profile.model = "unused"
                let key = try controller.store.key(for: profile, input: input)
                models = try await ProviderAPI.models(for: profile, key: key)
                if draft.model.isEmpty { draft.model = models.first ?? "" }
                notice = "已获取 \(models.count) 个可用模型。"
            } catch {
                failure = error.localizedDescription
            }
        }
    }

    private func runConnectionTests() {
        working = true
        failure = nil
        notice = nil
        let testClaude = draft.supportsClaude
        checkStatus = CheckStatus(codex: .checking, claude: testClaude ? .checking : .idle)

        Task {
            defer { working = false }
            do {
                let profile = try draft.validated()
                let key = try controller.store.key(for: profile, input: input)

                async let codexResult: Result<Void, Error> = {
                    do {
                        try await ProviderAPI.test(profile, key: key)
                        return .success(())
                    } catch {
                        return .failure(error)
                    }
                }()

                async let claudeResult: Result<Void, Error>? = {
                    guard testClaude else { return nil }
                    do {
                        try await ProviderAPI.testClaude(profile, key: key)
                        return .success(())
                    } catch {
                        return .failure(error)
                    }
                }()

                let (codexOutcome, claudeOutcome) = await (codexResult, claudeResult)
                var errors: [String] = []

                switch codexOutcome {
                case .success:
                    checkStatus.codex = .passed
                case .failure(let err):
                    checkStatus.codex = .failed(err.localizedDescription)
                    errors.append("ChatGPT (Responses): \(err.localizedDescription)")
                }

                if let claudeOutcome {
                    switch claudeOutcome {
                    case .success:
                        checkStatus.claude = .passed
                    case .failure(let err):
                        checkStatus.claude = .failed(err.localizedDescription)
                        errors.append("Claude (Anthropic): \(err.localizedDescription)")
                    }
                }

                if errors.isEmpty {
                    notice = testClaude
                        ? "连接成功，ChatGPT Responses API 与 Claude Anthropic API 均可用。"
                        : "连接成功，Responses 流式接口可用。"
                } else {
                    failure = errors.joined(separator: "\n")
                }
            } catch {
                checkStatus = CheckStatus()
                failure = error.localizedDescription
            }
        }
    }
}
