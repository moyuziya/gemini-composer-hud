import ComposerHUDCore
import SwiftUI

/// Inline bottom-toolbar 3-indicator cluster (`◔ 25.4%` · `⏱ 153.2 tok/s` · `◎ 95% / 97%`),
/// visually matching the screenshot and opening each corresponding floating popover on click.
struct ComposerMetricsPillView: View {
    let context: ContextWindowSnapshot
    let stats: SessionStatsSnapshot
    let quota: QuotaSnapshot
    var activeModelName: String? = nil
    let placementMode: MetricsPlacementMode
    let activePopover: ActivePopoverKind?
    let isDark: Bool
    let onTap: (ActivePopoverKind, CGRect) -> Void

    @State private var hovered: ActivePopoverKind?

    private var isCompact: Bool {
        placementMode == .inlineCompact || placementMode == .inlineMicro
    }

    var body: some View {
        let isElevated = placementMode == .elevatedAboveComposer
        HStack(spacing: isCompact ? 4 : 8) {
            contextTrigger
            speedTrigger
            quotaTrigger
        }
        .padding(.horizontal, isElevated ? 10 : (isCompact ? 2 : 4))
        .padding(.vertical, isElevated ? 3 : 1)
        .background {
            if isElevated {
                Capsule(style: .continuous)
                    .fill(isDark ? Color(hex: 0x1E232D, alpha: 0.90) : Color.white.opacity(0.92))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08), lineWidth: 0.7)
                    )
                    .shadow(color: Color.black.opacity(0.10), radius: 6, x: 0, y: 2)
            }
        }
    }

    // MARK: - 1. Context Ring Trigger (`◔ 25.4%`) — NEVER hides percentage text!

    private var contextTrigger: some View {
        let tone = contextToneColor
        return TriggerPillButton(
            kind: .context,
            isActive: activePopover == .context,
            isHovered: hovered == .context,
            isCompact: isCompact,
            isDark: isDark,
            onHover: { hovered = $0 ? .context : (hovered == .context ? nil : hovered) },
            onTap: { onTap(.context, $0) }
        ) {
            HStack(spacing: isCompact ? 3.5 : 5) {
                ContextRingGlyph(fraction: context.usedPercent / 100.0, tone: tone, isDark: isDark)
                    .frame(width: 14.5, height: 14.5)
                Text(HUDFormatter.formatPercent(context.usedPercent))
                    .font(.system(size: isCompact ? 12 : 12.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(tone)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - 2. Speedometer Trigger (`⏱ 153.2 tok/s`)

    private var speedTrigger: some View {
        let tps = stats.latestTps > 0 ? stats.latestTps : stats.avgTps
        let tone = SemanticHUDColor.speedTone(tps: tps, isDark: isDark)
        let speedLabel: String = {
            if tps <= 0 { return "—" }
            switch placementMode {
            case .inlineFull, .elevatedAboveComposer:
                return String(format: "%.1f tok/s", tps)
            case .inlineCompact, .inlineMicro:
                return String(format: "%.0f t/s", tps)
            }
        }()

        return TriggerPillButton(
            kind: .stats,
            isActive: activePopover == .stats,
            isHovered: hovered == .stats,
            isCompact: isCompact,
            isDark: isDark,
            onHover: { hovered = $0 ? .stats : (hovered == .stats ? nil : hovered) },
            onTap: { onTap(.stats, $0) }
        ) {
            HStack(spacing: isCompact ? 3.5 : 4.5) {
                SpeedometerGlyph(tps: tps, tone: tone)
                    .frame(width: 15, height: 15)
                Text(speedLabel)
                    .font(.system(size: isCompact ? 12 : 12.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(tone)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - 3. Dual Concentric Quota Trigger (`◎ 95% / 97%`)

    private var quotaTrigger: some View {
        let primary = quota.pool(forModelName: activeModelName)
        let fiveH = primary?.fiveHourRemainingPct
        let weekly = primary?.weeklyRemainingPct

        let outerColor = fiveH.map { SemanticHUDColor.quotaTone(remainingPct: $0, isDark: isDark) }
            ?? (isDark ? Color.white.opacity(0.70) : Color(hex: 0x525866))
        let innerColor = weekly.map { SemanticHUDColor.quotaTone(remainingPct: $0, isDark: isDark) }
            ?? outerColor

        return TriggerPillButton(
            kind: .quota,
            isActive: activePopover == .quota,
            isHovered: hovered == .quota,
            isCompact: isCompact,
            isDark: isDark,
            onHover: { hovered = $0 ? .quota : (hovered == .quota ? nil : hovered) },
            onTap: { onTap(.quota, $0) }
        ) {
            HStack(spacing: isCompact ? 3.5 : 5) {
                DualQuotaRingGlyph(
                    outerFraction: Double(fiveH ?? 100) / 100.0,
                    innerFraction: Double(weekly ?? fiveH ?? 100) / 100.0,
                    outerColor: outerColor,
                    innerColor: innerColor,
                    isMuted: fiveH == nil && weekly == nil,
                    isDark: isDark
                )
                .frame(width: 15.5, height: 15.5)

                if let f = fiveH, let w = weekly {
                    HStack(spacing: isCompact ? 1.5 : 3) {
                        Text(isCompact ? "\(f)" : "\(f)%")
                            .foregroundStyle(outerColor)
                        Text("/")
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(isDark ? Color.white.opacity(0.38) : Color.black.opacity(0.32))
                        Text("\(w)%")
                            .foregroundStyle(innerColor)
                    }
                    .font(.system(size: isCompact ? 12 : 12.5, weight: .medium))
                    .monospacedDigit()
                    .opacity(quota.isStale ? 0.78 : 1.0)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                } else if let f = fiveH ?? weekly {
                    Text("\(f)%")
                        .font(.system(size: isCompact ? 12 : 12.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(outerColor)
                        .opacity(quota.isStale ? 0.78 : 1.0)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                } else {
                    Text(quota.localFiveHourTokens > 0 ? HUDFormatter.compactChineseTokens(quota.localFiveHourTokens) : "额度")
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(isDark ? Color.white.opacity(0.62) : Color(hex: 0x6B7280))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var contextToneColor: Color {
        SemanticHUDColor.contextTone(usedPercent: context.usedPercent, isDark: isDark)
    }
}

// MARK: - Trigger Pill Button with Local Geometry Capture

private struct TriggerPillButton<Content: View>: View {
    let kind: ActivePopoverKind
    let isActive: Bool
    let isHovered: Bool
    let isCompact: Bool
    let isDark: Bool
    let onHover: (Bool) -> Void
    let onTap: (CGRect) -> Void
    @ViewBuilder let label: Content

    @State private var localFrame: CGRect = .zero

    var body: some View {
        Button {
            onTap(localFrame)
        } label: {
            label
                .padding(.horizontal, isCompact ? 3.5 : 5.5)
                .padding(.vertical, 3.5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(backgroundColor)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover(perform: onHover)
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { localFrame = geo.frame(in: .named("overlaySpace")) }
                    .onChange(of: geo.frame(in: .named("overlaySpace"))) { _, next in
                        localFrame = next
                    }
            }
        )
    }

    private var backgroundColor: Color {
        if isActive {
            return isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.08)
        }
        if isHovered {
            return isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)
        }
        return .clear
    }
}

// MARK: - Crisp Vector Glyphs Matching Screenshot Aesthetics

struct ContextRingGlyph: View {
    let fraction: Double
    let tone: Color
    let isDark: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.14), lineWidth: 2.0)
            Circle()
                .trim(from: 0, to: max(0.02, min(1.0, fraction)))
                .stroke(tone, style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(1)
    }
}

struct SpeedometerGlyph: View {
    let tps: Double
    let tone: Color

    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2 - 1.3
            let circle = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            ctx.stroke(circle, with: .color(tone), style: StrokeStyle(lineWidth: 1.45))

            // Gauge ticks along upper half
            for tick in 0 ... 4 {
                let a = Double.pi * (1.15 + Double(tick) * 0.175)
                let p1 = CGPoint(x: center.x + cos(a) * (r - 2.2), y: center.y + sin(a) * (r - 2.2))
                let p2 = CGPoint(x: center.x + cos(a) * (r - 0.6), y: center.y + sin(a) * (r - 0.6))
                var tp = Path()
                tp.move(to: p1)
                tp.addLine(to: p2)
                ctx.stroke(tp, with: .color(tone.opacity(0.65)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
            }

            // Needle angled by speed (0 -> left-bottom, 200+ -> right-up)
            let norm = max(0.0, min(1.0, tps / 200.0))
            let needleAngle = Double.pi * (1.22 + norm * 0.58)
            var needle = Path()
            needle.move(to: center)
            needle.addLine(to: CGPoint(x: center.x + cos(needleAngle) * (r - 2.4), y: center.y + sin(needleAngle) * (r - 2.4)))
            ctx.stroke(needle, with: .color(tone), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))

            let hub = Path(ellipseIn: CGRect(x: center.x - 1.2, y: center.y - 1.2, width: 2.4, height: 2.4))
            ctx.fill(hub, with: .color(tone))
        }
    }
}

struct DualQuotaRingGlyph: View {
    let outerFraction: Double
    let innerFraction: Double
    let outerColor: Color
    let innerColor: Color
    let isMuted: Bool
    let isDark: Bool

    var body: some View {
        let track = isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.12)
        ZStack {
            // Outer 5h ring
            Circle()
                .stroke(track, lineWidth: 1.9)
            Circle()
                .trim(from: 0, to: isMuted ? 0.35 : max(0.03, min(1.0, outerFraction)))
                .stroke(outerColor, style: StrokeStyle(lineWidth: 1.9, lineCap: .round))
                .rotationEffect(.degrees(-90))

            // Inner 7d weekly ring
            Circle()
                .inset(by: 3.3)
                .stroke(track, lineWidth: 1.7)
            Circle()
                .inset(by: 3.3)
                .trim(from: 0, to: isMuted ? 0.65 : max(0.03, min(1.0, innerFraction)))
                .stroke(innerColor, style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(1)
    }
}
