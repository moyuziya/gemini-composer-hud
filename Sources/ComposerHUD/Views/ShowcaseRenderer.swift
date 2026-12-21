import AppKit
import ComposerHUDCore
import SwiftUI

/// Headless, zero-focus-stealing 2× Retina showcase renderer for visual self-verification & user preview.
@MainActor
enum ShowcaseRenderer {
    static func renderAll(to outputDir: URL) throws {
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        try savePNG(
            view: ComposerAndPopoversShowcaseView(),
            size: CGSize(width: 1120, height: 760),
            to: outputDir.appendingPathComponent("showcase-composer-and-popovers.png")
        )

        try savePNG(
            view: SixteenSeasonsGalleryView(),
            size: CGSize(width: 1520, height: 960),
            to: outputDir.appendingPathComponent("showcase-16-seasons-grid.png")
        )
    }

    private static func savePNG<V: View>(view: V, size: CGSize, to url: URL) throws {
        let framed = view.frame(width: size.width, height: size.height)
        let renderer = ImageRenderer(content: framed)
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else {
            throw NSError(domain: "ShowcaseRenderer", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to rasterize \(url.lastPathComponent)"])
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "ShowcaseRenderer", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
        }
        try pngData.write(to: url)
    }

    // MARK: - Sample Showcase Data (used strictly for offline visual verification gallery)

    static let sampleContext = ContextWindowSnapshot(
        usedTokens: 199_754,
        maxTokens: 786_432,
        usedPercent: 25.4,
        cachedTokens: 197_626,
        newInputTokens: 2_128,
        cacheReusePercent: 98.9,
        newInputPercent: 1.1,
        categories: [
            ContextCategoryItem(id: "m", label: "消息", tokens: 175_240, percent: 22.3, colorHex: 0x3B82F6, children: [
                ContextCategoryChild(id: "m1", label: "历史对话轮次", tokens: 128_400, percent: 16.3),
                ContextCategoryChild(id: "m2", label: "工具返回结果", tokens: 46_840, percent: 6.0)
            ]),
            ContextCategoryItem(id: "sp", label: "系统提示", tokens: 3_855, percent: 0.5, colorHex: 0xF97316, children: [
                ContextCategoryChild(id: "sp1", label: "基础指令", tokens: 3_855, percent: 0.5)
            ]),
            ContextCategoryItem(id: "st", label: "系统工具", tokens: 9_824, percent: 1.2, colorHex: 0x10B981, children: [
                ContextCategoryChild(id: "st1", label: "文件与命令工具", tokens: 9_824, percent: 1.2)
            ]),
            ContextCategoryItem(id: "sk", label: "技能", tokens: 5_027, percent: 0.6, colorHex: 0x8B7355),
            ContextCategoryItem(id: "sa", label: "子智能体", tokens: 2_903, percent: 0.4, colorHex: 0x6366F1),
            ContextCategoryItem(id: "pl", label: "插件", tokens: 1_634, percent: 0.2, colorHex: 0xA855F7, children: [
                ContextCategoryChild(id: "pl1", label: "已安装扩展", tokens: 1_634, percent: 0.2)
            ]),
            ContextCategoryItem(id: "oh", label: "其他开销", tokens: 561, percent: 0.1, colorHex: 0xA1A1AA),
            ContextCategoryItem(id: "mcp", label: "MCP 工具", tokens: 391, percent: 0.0, colorHex: 0x9CA3AF),
            ContextCategoryItem(id: "ru", label: "规则", tokens: 319, percent: 0.0, colorHex: 0x94A3B8),
            ContextCategoryItem(id: "free", label: "剩余空间", tokens: 586_678, percent: 74.6, colorHex: 0xE5E7EB, isFreeSpace: true)
        ]
    )

    static let sampleStats = SessionStatsSnapshot(
        conversationId: "showcase",
        title: "Showcase",
        turns: 12,
        steps: 372,
        modelName: "gemini-4-neon",
        totalTokens: 31_765_000,
        totalInputTokens: 1_420_000,
        totalCachedTokens: 29_980_000,
        totalOutputTokens: 365_000,
        totalThinkingTokens: 124_000,
        estimatedCostUSD: 10.78,
        avgTps: 139.9,
        peakTps: 187.8,
        latestTps: 153.2,
        recentMeanTps: 128,
        cacheHitPercent: 94.5,
        modelTimeSec: 1838,
        toolTimeSec: 1584,
        avgTtftSec: 9.5,
        latestTtftSec: 6.2,
        recentPoints: [
            ThroughputPoint(stepIndex: 1, tps: 118, cacheHitPercent: 98, outputTokens: 820, ttftSec: 7.4, isStreaming: true),
            ThroughputPoint(stepIndex: 2, tps: 132, cacheHitPercent: 97, outputTokens: 1120, ttftSec: 8.1, isStreaming: true),
            ThroughputPoint(stepIndex: 3, tps: 94, cacheHitPercent: 99, outputTokens: 640, ttftSec: 11.2, isStreaming: true),
            ThroughputPoint(stepIndex: 4, tps: 88, cacheHitPercent: 98, outputTokens: 910, ttftSec: 9.8, isStreaming: true),
            ThroughputPoint(stepIndex: 5, tps: 141, cacheHitPercent: 99, outputTokens: 1480, ttftSec: 7.9, isStreaming: true),
            ThroughputPoint(stepIndex: 6, tps: 152, cacheHitPercent: 98, outputTokens: 1620, ttftSec: 8.5, isStreaming: true),
            ThroughputPoint(stepIndex: 7, tps: 102, cacheHitPercent: 62, outputTokens: 540, ttftSec: 14.0, isStreaming: true),
            ThroughputPoint(stepIndex: 8, tps: 149, cacheHitPercent: 96, outputTokens: 1390, ttftSec: 9.2, isStreaming: true),
            ThroughputPoint(stepIndex: 9, tps: 168, cacheHitPercent: 99, outputTokens: 1840, ttftSec: 8.0, isStreaming: true),
            ThroughputPoint(stepIndex: 10, tps: 144, cacheHitPercent: 95, outputTokens: 1210, ttftSec: 10.4, isStreaming: true),
            ThroughputPoint(stepIndex: 11, tps: 116, cacheHitPercent: 98, outputTokens: 980, ttftSec: 11.8, isStreaming: true),
            ThroughputPoint(stepIndex: 12, tps: 164, cacheHitPercent: 99, outputTokens: 1710, ttftSec: 7.6, isStreaming: true),
            ThroughputPoint(stepIndex: 13, tps: 176, cacheHitPercent: 99, outputTokens: 1920, ttftSec: 7.1, isStreaming: true),
            ThroughputPoint(stepIndex: 14, tps: 153.2, cacheHitPercent: 99, outputTokens: 1563, ttftSec: 9.5, isStreaming: true)
        ],
        isWorking: false,
        compactionCount: 1
    )

    static let sampleQuota = QuotaSnapshot(
        source: .officialSidecar,
        updatedAt: Date(),
        pools: [
            QuotaPoolSnapshot(
                id: "gemini",
                displayName: "Gemini",
                fiveHourRemainingPct: 95,
                fiveHourResetDate: Date().addingTimeInterval(3 * 3600 + 22 * 60),
                weeklyRemainingPct: 97,
                weeklyResetDate: Date().addingTimeInterval(6 * 86400 + 6 * 3600),
                pacePlan: WeeklyPacePlan(
                    dayIndex: 1,
                    totalDays: 7,
                    expectedRemainingFraction: 0.89,
                    aheadOfPacePct: -8,
                    dailyAllowancePct: 14,
                    estimatedRunwayDays: 18.4
                )
            )
        ]
    )

    static let sampleGit = GitWorkspaceSnapshot(
        workspacePath: "/Projects/gemini-composer-hud",
        projectName: "gemini-composer-hud",
        isGitRepo: true,
        currentBranch: "main",
        dirtyCount: 2,
        branches: [
            GitBranchItem(name: "main", isCurrent: true),
            GitBranchItem(name: "feat/four-seasons", isCurrent: false),
            GitBranchItem(name: "fix/quota-bridge", isCurrent: false)
        ]
    )
}

/// Full composer + all 3 click popovers side-by-side verification canvas (matching `card-composer.png` layout).
private struct ComposerAndPopoversShowcaseView: View {
    var body: some View {
        let palette = SeasonalAtmospherePalette.resolve(season: .winter, daypart: .daylight)
        let cardRect = CGRect(x: 24, y: 42, width: 820, height: 92)

        ZStack {
            LinearGradient(
                colors: [Color(hex: 0xEEF2F7), Color(hex: 0xE6ECF4)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 24) {
                // Top row: all 3 click-popover cards cleanly displayed
                HStack(alignment: .bottom, spacing: 18) {
                    ContextPopoverView(context: ShowcaseRenderer.sampleContext, isDark: false)
                    SessionStatsPopoverView(stats: ShowcaseRenderer.sampleStats, preferences: HUDPreferences(), isDark: false)
                    QuotaPopoverView(quota: ShowcaseRenderer.sampleQuota, isDark: false, onRefresh: {})
                }

                // Bottom: simulated Gemini.app composer with our exact overlay mounted on top
                ZStack(alignment: .topLeading) {
                    // Simulated Gemini.app native white composer card
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.white)
                        .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 3)
                        .frame(width: cardRect.width, height: cardRect.height)
                        .position(x: cardRect.midX, y: cardRect.midY)

                    // Simulated native Gemini controls inside card
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Ask anything, @ to mention, / for workflows")
                            .font(.system(size: 14.5))
                            .foregroundStyle(Color(hex: 0x8E95A2))
                            .padding(.top, 2)

                        HStack(spacing: 12) {
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Color(hex: 0x4B5563))
                            HStack(spacing: 5) {
                                Image(systemName: "sparkle")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color(hex: 0x3B82F6))
                                Text("Gemini 4 Neon")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Color(hex: 0x1F2430))
                                Text("Extra High")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(Color(hex: 0x6B7280))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 9))
                                    .foregroundStyle(Color(hex: 0x6B7280))
                            }
                            Spacer()
                            HStack(spacing: 10) {
                                HStack(spacing: 4) {
                                    Image(systemName: "shield")
                                        .font(.system(size: 12))
                                    Text("Turbo")
                                        .font(.system(size: 12.5, weight: .medium))
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 8.5))
                                }
                                .foregroundStyle(Color(hex: 0x4B5563))
                                Image(systemName: "mic")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color(hex: 0x4B5563))
                                Circle()
                                    .fill(Color(hex: 0x111827))
                                    .frame(width: 28, height: 28)
                                    .overlay(
                                        Image(systemName: "waveform")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.white)
                                    )
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .frame(width: cardRect.width, height: cardRect.height)
                    .position(x: cardRect.midX, y: cardRect.midY)

                    // OUR OVERLAY LAYERS:
                    SeasonalAtmosphereView(
                        cardRect: cardRect,
                        cornerRadius: 20,
                        palette: palette,
                        animateParticles: false,
                        staticTime: 18.4
                    )

                    ComposerPerimeterView(
                        cardRect: cardRect,
                        cornerRadius: 20,
                        quotaFraction: 0.95,
                        showQuotaHalo: true,
                        isWorking: false,
                        showWorkingBeam: false,
                        palette: palette
                    )

                    ComposerGitBarView(
                        git: ShowcaseRenderer.sampleGit,
                        isActivePopover: false,
                        isDark: false,
                        onOpenFolder: { _ in },
                        onTapBranch: { _ in }
                    )
                    .position(x: cardRect.minX + 150, y: cardRect.minY - 22)

                    ComposerMetricsPillView(
                        context: ShowcaseRenderer.sampleContext,
                        stats: ShowcaseRenderer.sampleStats,
                        quota: ShowcaseRenderer.sampleQuota,
                        placementMode: .inlineFull,
                        activePopover: nil,
                        isDark: false,
                        onTap: { _, _ in }
                    )
                    .position(x: cardRect.minX + 408, y: cardRect.maxY - 25)
                }
                .frame(width: 868, height: 152)
            }
            .padding(24)
        }
    }
}

/// Complete 4 Seasons × 4 Dayparts (16 living states) visual quality inspection grid.
private struct SixteenSeasonsGalleryView: View {
    private let seasons = Season.allCases
    private let dayparts = Daypart.allCases

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0xECEFF5), Color(hex: 0xE2E8F0)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(spacing: 14) {
                HStack {
                    Text("四季 × 晨昏昼夜 · 16 种动态输入氛围总览")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Color(hex: 0x1E293B))
                    Spacer()
                    Text("春 · 夏 · 秋 · 冬  ×  晨曦 · 白昼 · 暮霞 · 星夜")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color(hex: 0x64748B))
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)

                // Column headers
                HStack(spacing: 14) {
                    Color.clear.frame(width: 58, height: 20)
                    ForEach(dayparts) { dp in
                        Text("\(dp.zhName)  (\(dp.timeRangeText))")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color(hex: 0x475569))
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 24)

                // 4 × 4 Matrix
                VStack(spacing: 14) {
                    ForEach(seasons) { season in
                        HStack(spacing: 14) {
                            VStack(spacing: 3) {
                                Text(season.zhName)
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(Color(hex: 0x1E293B))
                                Text(season.enName)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(Color(hex: 0x64748B))
                            }
                            .frame(width: 58)

                            ForEach(dayparts) { dp in
                                SeasonMoodMiniCell(
                                    palette: SeasonalAtmospherePalette.resolve(season: season, daypart: dp),
                                    showWorkingBeam: (season == .summer && dp == .night) || (season == .autumn && dp == .dusk)
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }
        }
    }
}

private struct SeasonMoodMiniCell: View {
    let palette: SeasonalAtmospherePalette
    let showWorkingBeam: Bool

    var body: some View {
        let isNightCell = palette.daypart == .night
        let cardRect = CGRect(x: 14, y: 28, width: 306, height: 76)

        ZStack(alignment: .topLeading) {
            // Backdrop container (soft daylight paper or deep night glass)
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    isNightCell
                        ? LinearGradient(colors: [Color(hex: 0x121826), Color(hex: 0x1A2234)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(colors: [Color(hex: 0xF8FAFC), Color(hex: 0xF1F5F9)], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(isNightCell ? Color.white.opacity(0.08) : Color.black.opacity(0.06), lineWidth: 0.7)
                )

            // Title & subtitle footer
            VStack(alignment: .leading, spacing: 2) {
                Spacer()
                HStack {
                    Text(palette.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(isNightCell ? Color.white.opacity(0.90) : Color(hex: 0x1E293B))
                    Spacer()
                    Text(showWorkingBeam ? "运行流光态" : palette.subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(isNightCell ? Color.white.opacity(0.55) : Color(hex: 0x64748B))
                        .lineLimit(1)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }

            // Simulated composer card inside cell
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(isNightCell ? Color(hex: 0x1F2737) : Color.white)
                .shadow(color: Color.black.opacity(isNightCell ? 0.35 : 0.06), radius: 6, x: 0, y: 2)
                .frame(width: cardRect.width, height: cardRect.height)
                .position(x: cardRect.midX, y: cardRect.midY)

            // Placeholder text & mini bottom strip inside simulated composer
            VStack(alignment: .leading, spacing: 11) {
                Text("Ask anything, @ to mention...")
                    .font(.system(size: 11))
                    .foregroundStyle(isNightCell ? Color.white.opacity(0.38) : Color(hex: 0x94A3B8))

                HStack(spacing: 7) {
                    Text("+  ✦ Neon")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(isNightCell ? Color.white.opacity(0.70) : Color(hex: 0x475569))
                    Spacer()
                    HStack(spacing: 6) {
                        Text("25.4%").foregroundStyle(isNightCell ? Color.white.opacity(0.84) : Color(hex: 0x4B5563))
                        Text("153 t/s").foregroundStyle(SemanticHUDColor.green(isDark: isNightCell))
                        Text("95/97%").foregroundStyle(SemanticHUDColor.green(isDark: isNightCell))
                    }
                    .font(.system(size: 9.5, weight: .medium))
                    .monospacedDigit()
                    Spacer()
                    Circle()
                        .fill(isNightCell ? Color.white.opacity(0.85) : Color(hex: 0x111827))
                        .frame(width: 18, height: 18)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(width: cardRect.width, height: cardRect.height)
            .position(x: cardRect.midX, y: cardRect.midY)

            // Seasonal atmosphere canvas
            SeasonalAtmosphereView(
                cardRect: cardRect,
                cornerRadius: 17,
                palette: palette,
                animateParticles: false,
                staticTime: 16.5
            )

            // Quota Halo or Working Beam
            ComposerPerimeterView(
                cardRect: cardRect,
                cornerRadius: 17,
                quotaFraction: 0.95,
                showQuotaHalo: true,
                isWorking: showWorkingBeam,
                showWorkingBeam: showWorkingBeam,
                palette: palette,
                isDark: isNightCell,
                staticPhase: 42.0
            )
        }
        .frame(width: 334, height: 152)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
