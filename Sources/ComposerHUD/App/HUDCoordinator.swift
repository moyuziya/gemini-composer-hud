import AppKit
import ComposerHUDCore
import Foundation
import SwiftUI

/// Main coordinator wiring off-main-thread `Gemini.app` AX geometry, cached local SQLite telemetry,
/// periodic Git workspace refresh, official quota snapshots, 16-state seasonal clock, and persistent click popovers.
@MainActor
final class HUDCoordinator: ObservableObject {
    static let appVersion = "1.0.4"
    private static let prefsKey = "io.github.moyuziya.gemini-composer-hud.preferences.v1"

    @Published var preferences: HUDPreferences {
        didSet {
            savePreferences()
            recomputePalette()
            syncOverlay()
        }
    }

    @Published var geometry: GeminiComposerGeometry?
    @Published var layout: ComputedOverlayLayout?
    @Published var context: ContextWindowSnapshot = .empty
    @Published var stats: SessionStatsSnapshot = .empty
    @Published var quota: QuotaSnapshot = .unavailable
    @Published var git: GitWorkspaceSnapshot?
    @Published var activePopover: ActivePopoverKind?
    @Published var branchStatusMessage: String?
    @Published var resolvedPalette: SeasonalAtmospherePalette
    @Published var diagnosticNote: String = "正在连接 Gemini.app..."
    @Published var isAccessibilityTrusted: Bool = true
    @Published var isQuotaPluginInstalled: Bool = SystemSetupHelpers.isPluginInstalled
    @Published var isLaunchAtLoginEnabled: Bool = SystemSetupHelpers.isLaunchAtLoginEnabled
    @Published var pluginInstallFeedback: String?
    @Published var availableUpdate: ReleaseUpdateInfo?
    @Published var updateStatusText: String?
    @Published var isCheckingUpdate: Bool = false

    private let axTracker = GeminiAXTracker()
    private let panelController = OverlayPanelController()
    private let telemetryReader = ConversationTelemetryReader()
    private let gitReader = GitWorkspaceReader()
    private let quotaReader = QuotaFileReader()
    private let hostAppearanceReader = HostAppearanceReader()

    private var geometryTimer: Timer?
    private var telemetryTimer: Timer?
    private var clockTimer: Timer?

    private var lastObservedConversationId: String?
    private var lastLoadedWorkspacePath: String?
    private var lastLoggedNote: String = ""
    private var lastGitRefreshTime: Date = .distantPast
    private var lastLocalBurnRefresh: Date = .distantPast
    private var cachedLocalBurn: (fiveHour: Int, weekly: Int) = (0, 0)
    private var isProbeRunning = false
    private var isTelemetryTaskRunning = false

    // Exact SwiftUI-measured pill bounds so click-through hotzones never swallow clicks on empty space
    private var measuredMetricsRect: CGRect?
    private var measuredGitRect: CGRect?

    init() {
        let loaded = Self.loadPreferences()
        self.preferences = loaded
        self.resolvedPalette = loaded.resolvedPalette()

        panelController.onDismissPopover = { [weak self] in
            self?.dismissPopover()
        }
        panelController.onSpaceDidChange = { [weak self] in
            self?.dismissPopover()
        }
        panelController.setOverlayRootView(
            ComposerOverlayRootView(coordinator: self)
        )
        panelController.setPopoverRootView(
            PersistentPopoverRootView(coordinator: self) { [weak self] size in
                self?.panelController.updatePopoverContentSize(size)
            }
        )
    }

    func start() {
        scheduleGeometryProbe()
        refreshTelemetryAndQuota(forceGit: true)

        geometryTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.scheduleGeometryProbe() }
        }
        telemetryTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshTelemetryAndQuota(forceGit: false) }
        }
        clockTimer = Timer.scheduledTimer(withTimeInterval: 45.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.recomputePalette() }
        }
    }

    func stop() {
        geometryTimer?.invalidate()
        telemetryTimer?.invalidate()
        clockTimer?.invalidate()
        panelController.tearDown()
    }

    // MARK: - Off-Main-Thread AX Geometry Refresh

    func scheduleGeometryProbe() {
        guard preferences.enabled else {
            panelController.updateOverlayGeometry(layout: nil, hotzones: nil, visible: false)
            diagnosticNote = "悬浮层已暂停"
            return
        }
        guard !isProbeRunning else { return }
        isProbeRunning = true

        let isDark = resolveHostIsDark()
        let tracker = axTracker

        Task { [weak self] in
            let probe = await tracker.probeAsync(isDarkAppearance: isDark)
            guard let self else { return }
            self.isProbeRunning = false
            self.isAccessibilityTrusted = probe.isAccessibilityTrusted
            self.diagnosticNote = probe.diagnosticNote
            let logLine = "[HUD] trusted=\(probe.isAccessibilityTrusted) dragging=\(probe.isDragging) hasGeom=\(probe.geometry != nil) isDark=\(isDark) note=\(probe.diagnosticNote)"
            if logLine != self.lastLoggedNote {
                self.lastLoggedNote = logLine
                print(logLine)
                fflush(stdout)
            }

            guard !probe.isDragging, let geom = probe.geometry else {
                self.geometry = nil
                self.layout = nil
                self.panelController.updateOverlayGeometry(layout: nil, hotzones: nil, visible: false)
                return
            }

            let convChanged = (geom.activeConversationId != nil && geom.activeConversationId != self.lastObservedConversationId)
            if let cid = geom.activeConversationId {
                self.lastObservedConversationId = cid
            }

            self.geometry = geom
            let hasGit = self.preferences.showGitBar && self.git != nil
            let nextLayout = ComposerLayoutPlanner.plan(geometry: geom, showGitBar: hasGit)
            self.layout = nextLayout
            self.panelController.updateOverlayGeometry(
                layout: nextLayout,
                hotzones: self.resolvedHotzones(fallback: nextLayout?.interactiveRects ?? []),
                visible: nextLayout != nil
            )

            if convChanged {
                self.refreshTelemetryAndQuota(forceGit: true)
            }
        }
    }

    func reportMeasuredHotzones(metricsRect: CGRect?, gitRect: CGRect?) {
        if let m = metricsRect, m.width > 20, m.height > 10 {
            measuredMetricsRect = m.insetBy(dx: -4, dy: -2)
        }
        if let g = gitRect, g.width > 20, g.height > 10 {
            measuredGitRect = g.insetBy(dx: -4, dy: -2)
        } else if git == nil || !preferences.showGitBar {
            measuredGitRect = nil
        }
        if let layout {
            panelController.updateInteractiveHotzones(resolvedHotzones(fallback: layout.interactiveRects))
        }
    }

    private func resolvedHotzones(fallback: [CGRect]) -> [CGRect] {
        var zones: [CGRect] = []
        if let m = measuredMetricsRect {
            zones.append(m)
        } else if let first = fallback.first {
            zones.append(first)
        }
        if preferences.showGitBar && git != nil {
            if let g = measuredGitRect {
                zones.append(g)
            } else if fallback.count > 1 {
                zones.append(fallback[1])
            }
        }
        return zones
    }

    // MARK: - Telemetry, Quota & Periodic Git Refresh

    func refreshTelemetryAndQuota(forceGit: Bool) {
        guard !isTelemetryTaskRunning else { return }
        isTelemetryTaskRunning = true

        let desiredConvId = geometry?.activeConversationId ?? lastObservedConversationId
        let reader = telemetryReader
        let qReader = quotaReader
        let gReader = gitReader
        let now = Date()
        let shouldRefreshBurn = now.timeIntervalSince(lastLocalBurnRefresh) > 35 || cachedLocalBurn == (0, 0)
        let shouldRefreshGit = forceGit || now.timeIntervalSince(lastGitRefreshTime) > 8.0
        let prevBurn = cachedLocalBurn
        let prevWorkspace = lastLoadedWorkspacePath

        Task { [weak self] in
            let outcome = await Task.detached(priority: .utility) { () -> (ConversationTelemetryBundle?, (Int, Int), QuotaSnapshot, GitWorkspaceSnapshot?, Bool) in
                let convId = desiredConvId ?? reader.resolveLatestConversationId()
                let bundle = convId.flatMap { reader.loadTelemetry(conversationId: $0) }
                let burn: (Int, Int) = shouldRefreshBurn ? reader.readLocalRollingBurn() : prevBurn
                let quotaSnap = qReader.loadQuota(localFiveHourTokens: burn.0, localWeeklyTokens: burn.1)

                var gitSnap: GitWorkspaceSnapshot? = nil
                var didRefreshGit = false
                if let wsPath = bundle?.workspacePath, (shouldRefreshGit || wsPath != prevWorkspace) {
                    gitSnap = gReader.inspect(workspacePath: wsPath)
                    didRefreshGit = true
                }
                return (bundle, burn, quotaSnap, gitSnap, didRefreshGit)
            }.value

            guard let self else { return }
            self.isTelemetryTaskRunning = false
            let (bundle, burn, quotaSnap, gitSnap, didRefreshGit) = outcome
            if shouldRefreshBurn {
                self.cachedLocalBurn = burn
                self.lastLocalBurnRefresh = Date()
            }
            if didRefreshGit {
                self.lastGitRefreshTime = Date()
            }
            if let bundle {
                self.context = bundle.context
                self.stats = bundle.stats
                if let ws = bundle.workspacePath {
                    if let g = gitSnap {
                        self.git = g
                        self.lastLoadedWorkspacePath = ws
                    }
                } else {
                    self.git = nil
                    self.measuredGitRect = nil
                    self.lastLoadedWorkspacePath = nil
                }
            }
            self.quota = quotaSnap
            self.syncOverlay()
        }
    }

    func forceRefreshAll() {
        recomputePalette()
        scheduleGeometryProbe()
        refreshTelemetryAndQuota(forceGit: true)
    }

    // MARK: - Popover Interactions (Persistent Hosting, Zero State Reset!)

    func togglePopover(_ kind: ActivePopoverKind, triggerRectLocal: CGRect) {
        if activePopover == kind && panelController.isPopoverVisible {
            dismissPopover()
            return
        }
        activePopover = kind
        branchStatusMessage = nil

        let preferredWidth: CGFloat
        let allowKey: Bool
        switch kind {
        case .context:
            preferredWidth = 324; allowKey = false
        case .stats:
            preferredWidth = 298; allowKey = false
        case .quota:
            preferredWidth = 280; allowKey = false
        case .gitBranch:
            guard git != nil else { dismissPopover(); return }
            preferredWidth = 274; allowKey = true
        }

        panelController.presentPopover(
            triggerRectLocal: triggerRectLocal,
            preferredWidth: preferredWidth,
            allowKey: allowKey
        )
    }

    func dismissPopover() {
        activePopover = nil
        branchStatusMessage = nil
        panelController.hidePopover()
    }

    func openInFinder(_ path: String) {
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: path)
    }

    func switchGitBranch(_ branchName: String) {
        guard let ws = git?.workspacePath else { return }
        let reader = gitReader
        Task { [weak self] in
            let (msg, updatedGit) = await Task.detached(priority: .userInitiated) { () -> (String, GitWorkspaceSnapshot) in
                let res = reader.switchBranch(to: branchName, at: ws)
                let updated = reader.inspect(workspacePath: ws)
                switch res {
                case .success(let ok): return (ok, updated)
                case .failure(let err): return (err.localizedDescription, updated)
                }
            }.value
            guard let self else { return }
            self.git = updatedGit
            self.branchStatusMessage = msg
        }
    }

    func requestAccessibilityPermission() {
        SystemSetupHelpers.requestAccessibilityAndOpenSettings()
    }

    func installQuotaPlugin() {
        switch SystemSetupHelpers.installBundledQuotaPlugin() {
        case .success(let nodeBin):
            isQuotaPluginInstalled = true
            pluginInstallFeedback = HUDL10n.t(
                preferences.language,
                zh: "官方额度插件已安装（Node: \(nodeBin)），重启 Gemini.app 后自动生效",
                en: "Quota plugin installed (\(nodeBin)). Restart Gemini.app to activate."
            )
        case .failure(let err):
            pluginInstallFeedback = err.localizedDescription
        }
    }

    func toggleLaunchAtLogin(_ enabled: Bool) {
        if let err = SystemSetupHelpers.setLaunchAtLogin(enabled) {
            pluginInstallFeedback = err
        }
        isLaunchAtLoginEnabled = SystemSetupHelpers.isLaunchAtLoginEnabled
    }

    func checkVersionUpdate(silent: Bool = false) {
        guard !isCheckingUpdate else { return }
        isCheckingUpdate = true
        if !silent {
            updateStatusText = HUDL10n.t(preferences.language, zh: "正在检查 GitHub 新版本...", en: "Checking GitHub releases...")
        }
        Task { [weak self] in
            let res = await ReleaseUpdateChecker.checkLatest(currentVersion: Self.appVersion)
            guard let self else { return }
            self.isCheckingUpdate = false
            switch res {
            case .upToDate(let current):
                self.availableUpdate = nil
                if !silent {
                    self.updateStatusText = HUDL10n.t(
                        self.preferences.language,
                        zh: "当前已是最新版本 v\(current)",
                        en: "Up to date (v\(current))"
                    )
                }
            case .updateAvailable(let info):
                if silent && info.version == self.preferences.dismissedUpdateVersion {
                    return
                }
                self.availableUpdate = info
                self.updateStatusText = HUDL10n.t(
                    self.preferences.language,
                    zh: "发现新版本 v\(info.version)",
                    en: "Update available: v\(info.version)"
                )
            case .offlineOrUnavailable:
                if !silent {
                    self.updateStatusText = HUDL10n.t(
                        self.preferences.language,
                        zh: "当前版本 v\(Self.appVersion)（暂无法连接 GitHub）",
                        en: "v\(Self.appVersion) (offline / GitHub unreachable)"
                    )
                }
            }
        }
    }

    func dismissAvailableUpdate() {
        if let v = availableUpdate?.version {
            preferences.dismissedUpdateVersion = v
        }
        availableUpdate = nil
    }

    func openGitHubReleases() {
        let url = availableUpdate?.releaseURL ?? ReleaseUpdateChecker.fallbackReleasesPage
        guard ReleaseUpdateChecker.isAllowedReleaseURL(url) else { return }
        NSWorkspace.shared.open(url)
    }

    func openGitHubRepo() {
        if let url = URL(string: "https://github.com/\(ReleaseUpdateChecker.repoOwner)/\(ReleaseUpdateChecker.repoName)") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Helpers

    private func resolveHostIsDark() -> Bool {
        switch preferences.surfaceAppearance {
        case .light:
            return false
        case .dark:
            return true
        case .auto:
            // Prefer Antigravity/Gemini's own configured themeMode over macOS system appearance
            // (prevents white-on-white invisible context % when macOS is Dark Mode while Gemini.app is Light Mode!)
            if let antigravityDark = hostAppearanceReader.readAntigravityThemeIsDark() {
                return antigravityDark
            }
            if let geminiStyle = UserDefaults(suiteName: GeminiAXTracker.targetBundleIdentifier)?.string(forKey: "AppleInterfaceStyle") {
                return geminiStyle.caseInsensitiveCompare("dark") == .orderedSame
            }
            return NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        }
    }

    private func recomputePalette() {
        resolvedPalette = preferences.resolvedPalette()
    }

    private func syncOverlay() {
        guard let geom = geometry, preferences.enabled else { return }
        let hasGit = preferences.showGitBar && git != nil
        if let nextLayout = ComposerLayoutPlanner.plan(geometry: geom, showGitBar: hasGit) {
            layout = nextLayout
            panelController.updateOverlayGeometry(
                layout: nextLayout,
                hotzones: resolvedHotzones(fallback: nextLayout.interactiveRects),
                visible: true
            )
        }
    }

    private func savePreferences() {
        if let data = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(data, forKey: Self.prefsKey)
        }
    }

    private static func loadPreferences() -> HUDPreferences {
        if let data = UserDefaults.standard.data(forKey: Self.prefsKey),
           let decoded = try? JSONDecoder().decode(HUDPreferences.self, from: data) {
            return decoded
        }
        return HUDPreferences()
    }
}

/// Persistent SwiftUI root inside `popoverPanel` — observes `coordinator` reactively so 1.5s refreshes
/// update numbers seamlessly WITHOUT recreating views, collapsing rows, or wiping Git search input!
private struct PersistentPopoverRootView: View {
    @ObservedObject var coordinator: HUDCoordinator
    let onContentSizeChange: (CGSize) -> Void

    var body: some View {
        let isDark = coordinator.geometry?.isDarkAppearance ?? false
        let pad = OverlayPanelController.popoverShadowPadding

        Group {
            switch coordinator.activePopover {
            case .context:
                ContextPopoverView(context: coordinator.context, isDark: isDark)
            case .stats:
                SessionStatsPopoverView(stats: coordinator.stats, preferences: coordinator.preferences, isDark: isDark)
            case .quota:
                QuotaPopoverView(quota: coordinator.quota, isDark: isDark, onRefresh: {
                    coordinator.refreshTelemetryAndQuota(forceGit: true)
                })
            case .gitBranch:
                if let git = coordinator.git {
                    GitBranchPopoverView(
                        git: git,
                        isDark: isDark,
                        statusMessage: coordinator.branchStatusMessage,
                        onSelectBranch: { coordinator.switchGitBranch($0) },
                        onOpenInFinder: { coordinator.openInFinder(git.workspacePath) }
                    )
                } else {
                    EmptyView()
                }
            case nil:
                EmptyView()
            }
        }
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { onContentSizeChange(geo.size) }
                    .onChange(of: geo.size) { _, next in onContentSizeChange(next) }
            }
        )
        .padding(pad)
        .preferredColorScheme(isDark ? .dark : .light)
    }
}

/// Root SwiftUI canvas mounted inside the transparent fixed-envelope overlay NSPanel.
struct ComposerOverlayRootView: View {
    @ObservedObject var coordinator: HUDCoordinator

    var body: some View {
        GeometryReader { _ in
            if let layout = coordinator.layout {
                let isDark = coordinator.geometry?.isDarkAppearance ?? false
                let isAntigravity = (coordinator.geometry?.hostMode ?? .antigravityInGemini) == .antigravityInGemini
                let isWorking = isAntigravity && (coordinator.stats.isWorking || (coordinator.geometry?.hasCancelButtonVisible ?? false))
                let activeModel = coordinator.geometry?.activeModelName ?? coordinator.stats.modelName

                ZStack(alignment: .topLeading) {
                    // 1. Living 16-state Seasonal Atmosphere (works on BOTH native Gemini chat & Antigravity-in-Gemini!)
                    if coordinator.preferences.showSeasonalAtmosphere {
                        SeasonalAtmosphereView(
                            cardRect: layout.composerCardRect,
                            cornerRadius: 20,
                            palette: coordinator.resolvedPalette,
                            animateParticles: coordinator.preferences.animateParticles && (coordinator.geometry?.isHostFrontmost ?? false),
                            intensity: coordinator.preferences.atmosphereIntensity
                        )
                    }

                    // 2. Perimeter Quota Halo (Antigravity) / Ambient Seasonal Rim (Gemini Chat) + Working Beam
                    ComposerPerimeterView(
                        cardRect: layout.composerCardRect,
                        cornerRadius: 20,
                        quotaFraction: isAntigravity ? coordinator.quota.haloFraction(forModelName: activeModel) : nil,
                        showQuotaHalo: coordinator.preferences.showQuotaHalo,
                        isWorking: isWorking,
                        showWorkingBeam: coordinator.preferences.showWorkingBeam,
                        palette: coordinator.resolvedPalette,
                        isDark: isDark
                    )

                    // 3. Top Workspace & Git Branch Bar (Antigravity workspace mode only)
                    if isAntigravity && coordinator.preferences.showGitBar, let gitRect = layout.gitBarRect {
                        ComposerGitBarView(
                            git: coordinator.git,
                            isActivePopover: coordinator.activePopover == .gitBranch,
                            isDark: isDark,
                            onOpenFolder: { coordinator.openInFinder($0) },
                            onTapBranch: { rect in coordinator.togglePopover(.gitBranch, triggerRectLocal: rect) }
                        )
                        .background(
                            GeometryReader { geo in
                                Color.clear
                                    .onAppear { coordinator.reportMeasuredHotzones(metricsRect: nil, gitRect: geo.frame(in: .named("overlaySpace"))) }
                                    .onChange(of: geo.frame(in: .named("overlaySpace"))) { _, r in
                                        coordinator.reportMeasuredHotzones(metricsRect: nil, gitRect: r)
                                    }
                            }
                        )
                        .frame(width: gitRect.width, height: gitRect.height, alignment: .leading)
                        .position(x: gitRect.midX, y: gitRect.midY)
                    }

                    // 4. Inline Bottom Toolbar 3 Metrics Triggers (Antigravity mode only)
                    if isAntigravity {
                        ComposerMetricsPillView(
                            context: coordinator.context,
                            stats: coordinator.stats,
                            quota: coordinator.quota,
                            activeModelName: activeModel,
                            placementMode: layout.placementMode,
                            activePopover: coordinator.activePopover,
                            isDark: isDark,
                            onTap: { kind, rect in
                                coordinator.togglePopover(kind, triggerRectLocal: rect)
                            }
                        )
                        .background(
                            GeometryReader { geo in
                                Color.clear
                                    .onAppear { coordinator.reportMeasuredHotzones(metricsRect: geo.frame(in: .named("overlaySpace")), gitRect: nil) }
                                    .onChange(of: geo.frame(in: .named("overlaySpace"))) { _, r in
                                        coordinator.reportMeasuredHotzones(metricsRect: r, gitRect: nil)
                                    }
                            }
                        )
                        .frame(
                            width: layout.metricsBarRect.width,
                            height: layout.metricsBarRect.height,
                            alignment: layout.placementMode == .elevatedAboveComposer ? .trailing : .leading
                        )
                        .position(x: layout.metricsBarRect.midX, y: layout.metricsBarRect.midY)
                    }
                }
                .coordinateSpace(name: "overlaySpace")
            }
        }
    }
}
