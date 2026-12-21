import ComposerHUDCore
import SwiftUI

/// 1:1 recreation of `card-composer.png`'s 【会话统计】 click-popover with interactive Speed × Cache Hit dual-curve chart.
struct SessionStatsPopoverView: View {
    let stats: SessionStatsSnapshot
    let preferences: HUDPreferences
    let isDark: Bool

    @State private var selectedIndex: Int?
    @State private var showMoreStats = false

    var body: some View {
        PopoverCardChrome(width: 298, isDark: isDark) {
            VStack(alignment: .leading, spacing: 10) {
                Text("会话统计")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(secondaryText)

                VStack(spacing: 6.5) {
                    statRow("轮次 / 步数", value: "\(stats.turns) / \(stats.steps)")
                    statRow("实际模型", value: stats.modelName)
                    statRow("累计 Token", value: HUDFormatter.compactChineseTokens(stats.totalTokens))
                    statRow("API 参考费用", value: HUDFormatter.formatCost(usd: stats.estimatedCostUSD, inCNY: preferences.currencyIsCNY, rate: preferences.usdToCnyRate))
                    statRow("平均速度", value: stats.avgTps > 0 ? String(format: "%.1f tok/s", stats.avgTps) : "—")
                    statRow("峰值速度", value: stats.peakTps > 0 ? String(format: "%.1f tok/s", stats.peakTps) : "—")
                    statRow("最近速度", value: stats.latestTps > 0 ? String(format: "%.1f tok/s", stats.latestTps) : "—")
                }

                // Embedded Dual-Curve Chart Card (`近期吞吐与缓存`)
                dualCurveChartCard

                // Cache Hit & Expandable More Stats
                VStack(spacing: 7) {
                    statRow("缓存命中", value: HUDFormatter.formatPercent(stats.cacheHitPercent))

                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { showMoreStats.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Text("更多统计")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(primaryText)
                            Image(systemName: showMoreStats ? "chevron.down" : "chevron.right")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(mutedText)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if showMoreStats {
                        VStack(spacing: 5) {
                            compactSubRow("新增输入", HUDFormatter.compactChineseTokens(stats.totalInputTokens))
                            compactSubRow("缓存读取", HUDFormatter.compactChineseTokens(stats.totalCachedTokens))
                            compactSubRow("模型输出", HUDFormatter.compactChineseTokens(stats.totalOutputTokens))
                            if stats.totalThinkingTokens > 0 {
                                compactSubRow("深度思考", HUDFormatter.compactChineseTokens(stats.totalThinkingTokens))
                            }
                            if stats.compactionCount > 0 {
                                compactSubRow("压缩次数", "\(stats.compactionCount) 次")
                            }
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isDark ? Color.white.opacity(0.04) : Color(hex: 0xF7F8FA))
                        )
                    }
                }

                Divider()
                    .overlay(dividerColor)

                VStack(spacing: 6.5) {
                    statRow("模型用时", value: HUDFormatter.durationZH(stats.modelTimeSec))
                    statRow("工具用时", value: HUDFormatter.durationZH(stats.toolTimeSec))
                    statRow("首 Token 延迟", value: stats.avgTtftSec > 0 ? HUDFormatter.durationZH(stats.avgTtftSec) : "—")
                }
            }
            .padding(16)
        }
    }

    // MARK: - Dual-Curve Mini Chart

    private var dualCurveChartCard: some View {
        let points = stats.recentPoints
        let activeIdx = selectedIndex ?? max(0, points.count - 1)
        let activePoint: ThroughputPoint? = (activeIdx >= 0 && activeIdx < points.count) ? points[activeIdx] : nil

        return VStack(alignment: .leading, spacing: 7) {
            chartHeaderRow(pointCount: points.count)
            chartBodyView(points: points, activeIdx: activeIdx)
            chartLegendRow
            if let pt = activePoint {
                chartFooterRow(pt)
            }
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isDark ? Color.white.opacity(0.045) : Color(hex: 0xF8F9FB))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.05), lineWidth: 0.6)
                )
        )
    }

    private func chartHeaderRow(pointCount: Int) -> some View {
        let meanText = pointCount == 0 ? "暂无采样" : "近 \(pointCount) 次 均值 \(Int(stats.recentMeanTps.rounded())) tok/s"
        return HStack {
            Text("近期吞吐与缓存")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(secondaryText)
            Spacer()
            Text(meanText)
                .font(.system(size: 11, weight: .regular))
                .monospacedDigit()
                .foregroundStyle(secondaryText)
        }
    }

    @ViewBuilder
    private func chartBodyView(points: [ThroughputPoint], activeIdx: Int) -> some View {
        if points.count >= 2 {
            GeometryReader { geo in
                let width = max(1, geo.size.width)
                DualCurveCanvas(
                    points: points,
                    meanTps: stats.recentMeanTps,
                    selectedIndex: activeIdx,
                    isDark: isDark
                )
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let frac = max(0, min(1, value.location.x / width))
                            selectedIndex = Int((frac * Double(points.count - 1)).rounded())
                        }
                )
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let loc):
                        let frac = max(0, min(1, loc.x / width))
                        selectedIndex = Int((frac * Double(points.count - 1)).rounded())
                    case .ended:
                        selectedIndex = nil
                    }
                }
            }
            .frame(height: 58)
        } else {
            Text("进行 2 次以上对话响应后展示吞吐与缓存曲线")
                .font(.system(size: 11))
                .foregroundStyle(mutedText)
                .frame(maxWidth: .infinity, minHeight: 46, alignment: .center)
        }
    }

    private var chartLegendRow: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                Capsule().fill(SemanticHUDColor.chartBlue).frame(width: 8, height: 2.5)
                Text("速度 (tok/s)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(secondaryText)
            }
            Spacer()
            HStack(spacing: 4) {
                Capsule().fill(SemanticHUDColor.chartGreen).frame(width: 8, height: 2.5)
                Text("缓存命中率 (%)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(secondaryText)
            }
        }
    }

    private func chartFooterRow(_ pt: ThroughputPoint) -> some View {
        HStack(spacing: 8) {
            Text("输出 \(String(pt.outputTokens))")
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(secondaryText)
            Text("TTFT \(HUDFormatter.durationZH(pt.ttftSec))")
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(secondaryText)
            Spacer()
            Text(pt.isStreaming ? "流式" : "单次")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(secondaryText)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(isDark ? Color.white.opacity(0.08) : Color(hex: 0xEEF0F4))
                )
        }
    }

    private func statRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(secondaryText)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(primaryText)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private func compactSubRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(secondaryText)
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(primaryText)
        }
    }

    private var primaryText: Color { isDark ? Color.white.opacity(0.92) : Color(hex: 0x1F2430) }
    private var secondaryText: Color { isDark ? Color.white.opacity(0.68) : Color(hex: 0x525B6B) }
    private var mutedText: Color { isDark ? Color.white.opacity(0.55) : Color(hex: 0x6B7280) }
    private var dividerColor: Color { isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.07) }
}

private struct DualCurveCanvas: View {
    let points: [ThroughputPoint]
    let meanTps: Double
    let selectedIndex: Int
    let isDark: Bool

    var body: some View {
        Canvas { ctx, size in
            guard points.count >= 2 else { return }
            let padX: CGFloat = 5
            let padTop: CGFloat = 5
            let padBot: CGFloat = 5
            let w = max(1, size.width - padX * 2)
            let h = max(1, size.height - padTop - padBot)

            let maxTps = max(40.0, (points.map(\.tps).max() ?? 100.0) * 1.15)
            let stepX = w / CGFloat(points.count - 1)

            // Dashed mean speed reference line
            let meanY = padTop + h * CGFloat(1.0 - min(1.0, meanTps / maxTps))
            var dashLine = Path()
            dashLine.move(to: CGPoint(x: padX, y: meanY))
            dashLine.addLine(to: CGPoint(x: size.width - padX, y: meanY))
            ctx.stroke(
                dashLine,
                with: .color(isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.14)),
                style: StrokeStyle(lineWidth: 0.9, dash: [3.5, 3.5])
            )

            let speedPts: [CGPoint] = points.enumerated().map { idx, pt in
                CGPoint(
                    x: padX + CGFloat(idx) * stepX,
                    y: padTop + h * CGFloat(1.0 - max(0, min(1, pt.tps / maxTps)))
                )
            }
            let cachePts: [CGPoint] = points.enumerated().map { idx, pt in
                CGPoint(
                    x: padX + CGFloat(idx) * stepX,
                    y: padTop + h * CGFloat(1.0 - max(0, min(1, pt.cacheHitPercent / 100.0)))
                )
            }

            // Soft blue area fill under speed curve
            let speedLine = smoothPath(through: speedPts)
            var fillPath = speedLine
            if let last = speedPts.last, let first = speedPts.first {
                fillPath.addLine(to: CGPoint(x: last.x, y: size.height - padBot))
                fillPath.addLine(to: CGPoint(x: first.x, y: size.height - padBot))
                fillPath.closeSubpath()
                ctx.fill(
                    fillPath,
                    with: .linearGradient(
                        Gradient(colors: [
                            SemanticHUDColor.chartBlue.opacity(0.16),
                            SemanticHUDColor.chartBlue.opacity(0.01)
                        ]),
                        startPoint: CGPoint(x: 0, y: padTop),
                        endPoint: CGPoint(x: 0, y: size.height - padBot)
                    )
                )
            }

            // Green cache hit curve
            ctx.stroke(
                smoothPath(through: cachePts),
                with: .color(SemanticHUDColor.chartGreen.opacity(0.90)),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
            )

            // Blue speed curve
            ctx.stroke(
                speedLine,
                with: .color(SemanticHUDColor.chartBlue),
                style: StrokeStyle(lineWidth: 1.85, lineCap: .round, lineJoin: .round)
            )

            // Active point dot on speed curve
            let safeIdx = max(0, min(speedPts.count - 1, selectedIndex))
            let dot = speedPts[safeIdx]
            ctx.fill(
                Path(ellipseIn: CGRect(x: dot.x - 4.2, y: dot.y - 4.2, width: 8.4, height: 8.4)),
                with: .color(SemanticHUDColor.chartBlue.opacity(0.24))
            )
            ctx.fill(
                Path(ellipseIn: CGRect(x: dot.x - 2.6, y: dot.y - 2.6, width: 5.2, height: 5.2)),
                with: .color(SemanticHUDColor.chartBlue)
            )
        }
    }

    private func smoothPath(through pts: [CGPoint]) -> Path {
        var path = Path()
        guard let first = pts.first else { return path }
        path.move(to: first)
        guard pts.count > 1 else { return path }
        for i in 1 ..< pts.count {
            let prev = pts[i - 1]
            let curr = pts[i]
            let midX = (prev.x + curr.x) * 0.5
            path.addCurve(
                to: curr,
                control1: CGPoint(x: midX, y: prev.y),
                control2: CGPoint(x: midX, y: curr.y)
            )
        }
        return path
    }
}
