import AppKit
import ApplicationServices
import ComposerHUDCore
import SwiftUI

@MainActor
final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let coordinator: HUDCoordinator

    init(coordinator: HUDCoordinator) {
        self.coordinator = coordinator
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        super.init()

        if let button = statusItem.button {
            let img = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Gemini Composer HUD")
            img?.isTemplate = true
            button.image = img
            button.target = self
            button.action = #selector(toggleMenuPopover(_:))
        }

        popover.behavior = .transient
        popover.contentSize = NSSize(width: 356, height: 630)
        popover.contentViewController = NSHostingController(
            rootView: MenuBarControlCenterView(coordinator: coordinator)
        )

        // If Accessibility permission isn't granted yet, gently show the setup popover once on startup
        // so first-time users immediately see where the ✨ menu bar icon lives and can click "Grant" in 1 step!
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, !AXIsProcessTrusted(), !self.popover.isShown else { return }
            self.openPopover()
        }
    }

    func openPopover() {
        guard let button = statusItem.button, !popover.isShown else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    @objc private func toggleMenuPopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}

struct MenuBarControlCenterView: View {
    @ObservedObject var coordinator: HUDCoordinator

    private var lang: AppLanguage { coordinator.preferences.language }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                headerRow
                livePreviewStage
                updateBannerIfNeeded
                setupSectionIfNeeded
                seasonalControlsSection
                Divider()
                togglesSection
                Divider()
                liveMetricsStrip
                footerBar
            }
            .padding(14)
        }
        .frame(width: 356, height: 630)
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(rgba: coordinator.resolvedPalette.ridgeBack),
                                Color(rgba: coordinator.resolvedPalette.accentPrimary)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 32, height: 32)
                Image(systemName: seasonSymbol(coordinator.resolvedPalette.season))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(HUDL10n.paletteTitle(coordinator.resolvedPalette, lang: lang))
                    .font(.system(size: 13.5, weight: .semibold))
                Text(coordinator.diagnosticNote)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()

            // Language picker button
            Menu {
                ForEach(AppLanguage.allCases) { item in
                    Button {
                        coordinator.preferences.language = item
                    } label: {
                        HStack {
                            Text(item.nativeDisplayName)
                            if coordinator.preferences.language == item {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "globe")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(5)
                    .background(Circle().fill(Color.primary.opacity(0.06)))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Language / 界面语言")
        }
    }

    // MARK: - Live Interactive Seasonal Mini Preview Stage

    private var livePreviewStage: some View {
        let palette = coordinator.resolvedPalette
        let isNight = palette.daypart == .night
        let cardRect = CGRect(x: 12, y: 20, width: 304, height: 62)

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    isNight
                        ? LinearGradient(colors: [Color(hex: 0x111827), Color(hex: 0x1B253A)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(colors: [Color(hex: 0xF4F7FB), Color(hex: 0xEBF0F7)], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(isNight ? Color.white.opacity(0.09) : Color.black.opacity(0.06), lineWidth: 0.7)
                )

            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(isNight ? Color(hex: 0x1E2636) : Color.white)
                .shadow(color: Color.black.opacity(isNight ? 0.35 : 0.06), radius: 5, x: 0, y: 2)
                .frame(width: cardRect.width, height: cardRect.height)
                .position(x: cardRect.midX, y: cardRect.midY)

            VStack(alignment: .leading, spacing: 8) {
                Text("Ask Gemini or Antigravity...")
                    .font(.system(size: 10.5))
                    .foregroundStyle(isNight ? Color.white.opacity(0.38) : Color(hex: 0x94A3B8))
                HStack(spacing: 6) {
                    Text("+  ✦ Gemini")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(isNight ? Color.white.opacity(0.70) : Color(hex: 0x475569))
                    Spacer()
                    Text("\(HUDFormatter.formatPercent(coordinator.context.usedPercent))  ·  \(coordinator.stats.latestTps > 0 ? String(format: "%.0f t/s", coordinator.stats.latestTps) : "153 t/s")")
                        .font(.system(size: 9.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(SemanticHUDColor.green(isDark: isNight))
                    Spacer()
                    Circle()
                        .fill(isNight ? Color.white.opacity(0.85) : Color(hex: 0x111827))
                        .frame(width: 15, height: 15)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(width: cardRect.width, height: cardRect.height)
            .position(x: cardRect.midX, y: cardRect.midY)

            if coordinator.preferences.showSeasonalAtmosphere {
                SeasonalAtmosphereView(
                    cardRect: cardRect,
                    cornerRadius: 15,
                    palette: palette,
                    animateParticles: coordinator.preferences.animateParticles,
                    intensity: coordinator.preferences.atmosphereIntensity
                )
            }

            ComposerPerimeterView(
                cardRect: cardRect,
                cornerRadius: 15,
                quotaFraction: coordinator.quota.haloFraction ?? 0.95,
                showQuotaHalo: coordinator.preferences.showQuotaHalo,
                isWorking: false,
                showWorkingBeam: false,
                palette: palette,
                isDark: isNight
            )
        }
        .frame(width: 328, height: 94)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Non-Blocking Update Banner

    @ViewBuilder
    private var updateBannerIfNeeded: some View {
        if let info = coordinator.availableUpdate {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundStyle(SemanticHUDColor.chartBlue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(HUDL10n.t(lang, zh: "发现新版本 v\(info.version)", en: "New Version v\(info.version) Available"))
                        .font(.system(size: 11.5, weight: .semibold))
                    if !info.summaryNotes.isEmpty {
                        Text(info.summaryNotes)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer()
                Button(HUDL10n.t(lang, zh: "下载", en: "Get")) {
                    coordinator.openGitHubReleases()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)

                Button {
                    coordinator.dismissAvailableUpdate()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(9)
            .background(
                RoundedRectangle(cornerRadius: 9)
                    .fill(SemanticHUDColor.chartBlue.opacity(0.10))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(SemanticHUDColor.chartBlue.opacity(0.28), lineWidth: 0.7))
            )
        }
    }

    // MARK: - One-Click Setup & Onboarding

    @ViewBuilder
    private var setupSectionIfNeeded: some View {
        if !coordinator.isAccessibilityTrusted || !coordinator.isQuotaPluginInstalled || coordinator.pluginInstallFeedback != nil {
            VStack(alignment: .leading, spacing: 7) {
                if !coordinator.isAccessibilityTrusted {
                    HStack(spacing: 8) {
                        Image(systemName: "hand.raised.fill")
                            .foregroundStyle(SemanticHUDColor.amber)
                        Text(HUDL10n.t(lang, zh: "需要开启辅助功能权限才能贴合 Gemini 输入框", en: "Enable Accessibility to attach to Gemini.app"))
                            .font(.system(size: 11))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button(HUDL10n.t(lang, zh: "去授权", en: "Grant")) {
                            coordinator.requestAccessibilityPermission()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.mini)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(SemanticHUDColor.amber.opacity(0.12)))
                }

                if !coordinator.isQuotaPluginInstalled {
                    HStack(spacing: 8) {
                        Image(systemName: "puzzlepiece.extension.fill")
                            .foregroundStyle(SemanticHUDColor.chartBlue)
                        Text(HUDL10n.t(lang, zh: "安装官方额度桥接插件以开启 5h / 周实时双环", en: "Install quota bridge plugin for live 5h/weekly rings"))
                            .font(.system(size: 11))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button(HUDL10n.t(lang, zh: "一键安装", en: "Install")) {
                            coordinator.installQuotaPlugin()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(SemanticHUDColor.chartBlue.opacity(0.08)))
                }

                if let msg = coordinator.pluginInstallFeedback {
                    Text(msg)
                        .font(.system(size: 10.5))
                        .foregroundStyle(SemanticHUDColor.green)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - 16-State Season × Daypart × Intensity Picker

    private var seasonalControlsSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(HUDL10n.t(lang, zh: "四季 × 晨昏时光氛围（16 种状态）", en: "Seasons × Time of Day (16 Living Moods)", ja: "四季 × 朝昼夕夜（16の情景）", ko: "사계절 × 시간대 분위기 (16가지)", zhHant: "四季 × 晨昏時光氛圍（16 種狀態）"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            HStack(spacing: 4) {
                ForEach(SeasonOverride.allCases) { item in
                    choiceChip(
                        title: HUDL10n.seasonShort(item, lang: lang),
                        selected: coordinator.preferences.seasonOverride == item
                    ) {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            coordinator.preferences.seasonOverride = item
                        }
                    }
                }
            }

            HStack(spacing: 4) {
                ForEach(DaypartOverride.allCases) { item in
                    choiceChip(
                        title: HUDL10n.daypartShort(item, lang: lang),
                        selected: coordinator.preferences.daypartOverride == item
                    ) {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            coordinator.preferences.daypartOverride = item
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                Text(HUDL10n.t(lang, zh: "氛围浓度", en: "Intensity", ja: "濃さ", ko: "분위기 농도", zhHant: "氛圍濃度"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    ForEach(AtmosphereIntensity.allCases) { level in
                        choiceChip(
                            title: HUDL10n.intensityLabel(level, lang: lang),
                            selected: coordinator.preferences.atmosphereIntensity == level
                        ) {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                coordinator.preferences.atmosphereIntensity = level
                            }
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                Text(HUDL10n.t(lang, zh: "明暗配色", en: "Contrast", ja: "明暗", ko: "명암 테마", zhHant: "明暗配色"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    ForEach(SurfaceAppearanceMode.allCases) { mode in
                        let title: String = {
                            switch mode {
                            case .auto: return HUDL10n.t(lang, zh: "跟随 Gemini", en: "Auto", ja: "自動", ko: "자동", zhHant: "跟隨 Gemini")
                            case .light: return HUDL10n.t(lang, zh: "浅色", en: "Light", ja: "ライト", ko: "라이트", zhHant: "淺色")
                            case .dark: return HUDL10n.t(lang, zh: "深色", en: "Dark", ja: "ダーク", ko: "다크", zhHant: "深色")
                            }
                        }()
                        choiceChip(
                            title: title,
                            selected: coordinator.preferences.surfaceAppearance == mode
                        ) {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                coordinator.preferences.surfaceAppearance = mode
                                coordinator.scheduleGeometryProbe()
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Feature Toggles

    private var togglesSection: some View {
        VStack(spacing: 6.5) {
            Toggle(HUDL10n.t(lang, zh: "启用输入框悬浮增强", en: "Enable Composer HUD", ja: "コンポーザーHUDを有効化", ko: "컴포저 HUD 활성화"), isOn: $coordinator.preferences.enabled)
            Toggle(HUDL10n.t(lang, zh: "四季顶边景致 + 四角微纹", en: "Four-Season Ridge & Corner Art", ja: "四季の縁と角装飾", ko: "사계절 상단 능선 및 모서리 장식"), isOn: $coordinator.preferences.showSeasonalAtmosphere)
            Toggle(HUDL10n.t(lang, zh: "微粒子呼吸动效（樱瓣/流萤/落叶/雪尘）", en: "Animated Micro-Particles (Petals / Fireflies / Snow)", ja: "季節パーティクル（桜・蛍・紅葉・雪）", ko: "계절 입자 효과 (벚꽃/반딧불/단풍/눈)"), isOn: $coordinator.preferences.animateParticles)
            Toggle(HUDL10n.t(lang, zh: "额度环绕进度边框", en: "Perimeter Quota Halo Border", ja: "クォータ残量ハロー枠", ko: "할당량 테두리 헤일로"), isOn: $coordinator.preferences.showQuotaHalo)
            Toggle(HUDL10n.t(lang, zh: "AI 运行时边框流光", en: "Active Working Light Beam", ja: "実行中の回転ライトビーム", ko: "작업 중 회전 광선 테두리"), isOn: $coordinator.preferences.showWorkingBeam)
            Toggle(HUDL10n.t(lang, zh: "输入框顶部 Git 分支条", en: "Top Git Workspace & Branch Bar", ja: "上部 Git ブランチバー", ko: "상단 Git 브랜치 바"), isOn: $coordinator.preferences.showGitBar)
            Toggle(HUDL10n.t(lang, zh: "参考费用以人民币 (¥) 显示", en: "Display Est. Cost in CNY (¥)", ja: "参考費用を人民元(¥)で表示", ko: "예상 비용 위안화(¥) 표시"), isOn: $coordinator.preferences.currencyIsCNY)
            Toggle(HUDL10n.t(lang, zh: "开机自动启动", en: "Launch at Login", ja: "ログイン時に起動", ko: "로그인 시 자동 실행"), isOn: Binding(
                get: { coordinator.isLaunchAtLoginEnabled },
                set: { coordinator.toggleLaunchAtLogin($0) }
            ))
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .font(.system(size: 12))
    }

    // MARK: - Live Telemetry Strip

    private var liveMetricsStrip: some View {
        HStack(spacing: 12) {
            miniMetric(title: HUDL10n.t(lang, zh: "上下文", en: "Context"), value: HUDFormatter.formatPercent(coordinator.context.usedPercent))
            miniMetric(title: HUDL10n.t(lang, zh: "速率", en: "Speed"), value: coordinator.stats.latestTps > 0 ? String(format: "%.1f t/s", coordinator.stats.latestTps) : "—")
            miniMetric(title: HUDL10n.t(lang, zh: "缓存命中", en: "Cache Hit"), value: HUDFormatter.formatPercent(coordinator.stats.cacheHitPercent))
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
    }

    // MARK: - Footer

    private var footerBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let updateText = coordinator.updateStatusText {
                Text(updateText)
                    .font(.system(size: 11))
                    .foregroundStyle(coordinator.availableUpdate != nil ? SemanticHUDColor.chartBlue : SemanticHUDColor.green)
            }

            HStack(spacing: 6) {
                Text("v\(HUDCoordinator.appVersion)")
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                Button(HUDL10n.t(lang, zh: "检查更新", en: "Updates")) {
                    coordinator.checkVersionUpdate(silent: false)
                }
                .buttonStyle(.link)
                .font(.system(size: 11))

                Button("GitHub") {
                    coordinator.openGitHubRepo()
                }
                .buttonStyle(.link)
                .font(.system(size: 11))

                Spacer()

                Button(HUDL10n.t(lang, zh: "刷新", en: "Refresh")) {
                    coordinator.forceRefreshAll()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(HUDL10n.t(lang, zh: "退出", en: "Quit")) {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    private func choiceChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor.opacity(0.65) : .clear, lineWidth: 0.9)
                )
        }
        .buttonStyle(.plain)
    }

    private func miniMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func seasonSymbol(_ season: Season) -> String {
        switch season {
        case .spring: return "camera.macro"
        case .summer: return "drop.fill"
        case .autumn: return "leaf.fill"
        case .winter: return "snowflake"
        }
    }
}
