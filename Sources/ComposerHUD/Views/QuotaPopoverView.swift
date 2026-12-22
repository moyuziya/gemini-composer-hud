import ComposerHUDCore
import SwiftUI

/// 1:1 recreation of `card-composer.png`'s 【账号额度】 click-popover with 5h/weekly bars,
/// 7-day uniform pace reference tick, runway planning, and honest local fallback.
struct QuotaPopoverView: View {
    let quota: QuotaSnapshot
    let isDark: Bool
    let onRefresh: () -> Void

    var body: some View {
        PopoverCardChrome(width: 280, isDark: isDark) {
            VStack(alignment: .leading, spacing: 11) {
                // Header + manual refresh
                HStack {
                    Text("账号额度")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(secondaryText)
                    Spacer()
                    Button(action: onRefresh) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(secondaryText)
                            .padding(4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("刷新额度数据")
                }

                Divider()
                    .overlay(dividerColor)

                if quota.source == .officialSidecar && !quota.pools.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(quota.pools) { pool in
                            poolSection(pool)
                        }
                        if quota.isStale {
                            Text(quota.hasResetElapsed
                                 ? "当前窗口已过重置时间，发送 /composer-hud 或等待下一次自动同步后即更新最新余量。"
                                 : "当前显示上次同步快照，发送 /composer-hud 或等待下一次自动同步即可刷新。")
                                .font(.system(size: 11))
                                .foregroundStyle(SemanticHUDColor.amber(isDark: isDark))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else {
                    localFallbackView
                }

                Divider()
                    .overlay(dividerColor)

                HStack(spacing: 6) {
                    Circle()
                        .fill(quota.source == .officialSidecar
                              ? (quota.isStale ? SemanticHUDColor.amber(isDark: isDark) : SemanticHUDColor.green(isDark: isDark))
                              : mutedText)
                        .frame(width: 6, height: 6)
                    Text(quota.source == .officialSidecar
                         ? (quota.isStale ? "上次同步快照（待刷新）" : "已接入官方额度通道")
                         : "本地只读统计模式")
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(mutedText)
                    Spacer()
                    if let updatedAt = quota.updatedAt {
                        Text(updatedAt, style: .time)
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(mutedText)
                    }
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private func poolSection(_ pool: QuotaPoolSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Circle()
                    .fill(Color(hex: 0x2563EB))
                    .frame(width: 6.5, height: 6.5)
                Text(pool.displayName)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(primaryText)
            }

            if let fiveH = pool.fiveHourRemainingPct {
                quotaBarBlock(
                    label: "5h",
                    countdown: HUDFormatter.countdownZH(until: pool.fiveHourResetDate),
                    remainingPct: fiveH,
                    paceTickFraction: nil
                )
            }

            if let weekly = pool.weeklyRemainingPct {
                quotaBarBlock(
                    label: "周",
                    countdown: HUDFormatter.countdownZH(until: pool.weeklyResetDate),
                    remainingPct: weekly,
                    paceTickFraction: pool.pacePlan?.expectedRemainingFraction
                )
            }

            if let pace = pool.pacePlan {
                VStack(spacing: 3.5) {
                    HStack {
                        Text("第 \(pace.dayIndex)/\(pace.totalDays) 天")
                            .font(.system(size: 11.5))
                            .monospacedDigit()
                            .foregroundStyle(secondaryText)
                        Spacer()
                        if pace.aheadOfPacePct > 2 {
                            Text("超前 \(pace.aheadOfPacePct)%")
                                .font(.system(size: 11.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(SemanticHUDColor.amber)
                        } else if pace.aheadOfPacePct < -2 {
                            Text("节余 \(-pace.aheadOfPacePct)%")
                                .font(.system(size: 11.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(SemanticHUDColor.green)
                        } else {
                            Text("节奏均衡")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(SemanticHUDColor.green)
                        }
                    }

                    HStack {
                        Text("后续日均 \(pace.dailyAllowancePct)%/天")
                            .font(.system(size: 11.5))
                            .monospacedDigit()
                            .foregroundStyle(secondaryText)
                        Spacer()
                        if let runway = pace.estimatedRunwayDays {
                            Text(String(format: "预计可撑 %.1f 天", runway))
                                .font(.system(size: 11.5))
                                .monospacedDigit()
                                .foregroundStyle(secondaryText)
                        } else {
                            Text("周期充裕")
                                .font(.system(size: 11.5))
                                .foregroundStyle(secondaryText)
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    private func quotaBarBlock(
        label: String,
        countdown: String,
        remainingPct: Int,
        paceTickFraction: Double?
    ) -> some View {
        let clamped = max(0, min(100, remainingPct))
        let fillColor: Color = clamped < 20 ? SemanticHUDColor.coralRed : (clamped < 45 ? SemanticHUDColor.amber : Color(hex: 0x2563EB))

        return VStack(spacing: 5) {
            HStack {
                Text(label)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(secondaryText)
                Spacer()
                Text(countdown)
                    .font(.system(size: 11.5))
                    .foregroundStyle(mutedText)
                Text("\(clamped)%")
                    .font(.system(size: 12.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(primaryText)
                    .frame(width: 38, alignment: .trailing)
            }

            GeometryReader { geo in
                let w = max(1, geo.size.width)
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(isDark ? Color.white.opacity(0.10) : Color(hex: 0xECEFF3))
                        .frame(height: 5.5)

                    Capsule(style: .continuous)
                        .fill(fillColor)
                        .frame(width: max(4, w * CGFloat(clamped) / 100.0), height: 5.5)

                    // Vertical 7-day uniform pace reference tick
                    if let tick = paceTickFraction {
                        let x = max(2, min(w - 2, w * CGFloat(tick)))
                        RoundedRectangle(cornerRadius: 1)
                            .fill(isDark ? Color.white.opacity(0.75) : Color(hex: 0x374151))
                            .frame(width: 1.6, height: 10)
                            .offset(x: x - 0.8)
                    }
                }
            }
            .frame(height: 10)
        }
    }

    private var localFallbackView: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Circle()
                    .fill(SemanticHUDColor.amber(isDark: isDark))
                    .frame(width: 6.5, height: 6.5)
                Text("本地实时用量统计")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(primaryText)
            }

            VStack(spacing: 6) {
                HStack {
                    Text("近 5 小时累计 Token")
                        .font(.system(size: 12))
                        .foregroundStyle(secondaryText)
                    Spacer()
                    Text(HUDFormatter.compactChineseTokens(quota.localFiveHourTokens))
                        .font(.system(size: 12.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(primaryText)
                }
                HStack {
                    Text("近 7 天累计 Token")
                        .font(.system(size: 12))
                        .foregroundStyle(secondaryText)
                    Spacer()
                    Text(HUDFormatter.compactChineseTokens(quota.localWeeklyTokens))
                        .font(.system(size: 12.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(primaryText)
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isDark ? Color.white.opacity(0.05) : Color(hex: 0xF7F8FA))
            )

            Text(quota.statusNote.isEmpty ? "重启 Gemini.app 激活官方额度插件后，这里将自动切换为 5h / 周实时剩余百分比与 7 天匀速节奏刻度。" : quota.statusNote)
                .font(.system(size: 11))
                .foregroundStyle(mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var primaryText: Color { isDark ? Color.white.opacity(0.92) : Color(hex: 0x1F2430) }
    private var secondaryText: Color { isDark ? Color.white.opacity(0.68) : Color(hex: 0x525B6B) }
    private var mutedText: Color { isDark ? Color.white.opacity(0.56) : Color(hex: 0x64748B) }
    private var dividerColor: Color { isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.07) }
}
