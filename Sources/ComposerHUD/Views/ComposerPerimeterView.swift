import ComposerHUDCore
import SwiftUI

/// Rounded perimeter progress halo (matching screenshot's glowing emerald green border with top-left remaining gap)
/// + honest subtle seasonal neutral rim when official quota is unavailable
/// + silky rotating Working Beam when the agent is actively working.
struct ComposerPerimeterView: View {
    let cardRect: CGRect
    let cornerRadius: CGFloat
    /// Nil when official quota sidecar is unavailable — avoids faking a 100% emerald quota ring.
    let quotaFraction: Double?
    let showQuotaHalo: Bool
    let isWorking: Bool
    let showWorkingBeam: Bool
    let palette: SeasonalAtmospherePalette
    var isDark: Bool = false
    var staticPhase: Double? = nil

    var body: some View {
        ZStack {
            if showQuotaHalo && !(isWorking && showWorkingBeam) {
                if let fraction = quotaFraction {
                    quotaHaloLayer(fraction: fraction)
                } else {
                    neutralSeasonalBorderLayer
                }
            }
            if isWorking && showWorkingBeam {
                workingBeamLayer
            }
        }
        .allowsHitTesting(false)
    }

    private func haloColor(for fraction: Double) -> Color {
        let pct = Int((max(0, min(1, fraction)) * 100).rounded())
        if pct < 20 { return SemanticHUDColor.red(isDark: isDark) }
        if pct < 50 { return SemanticHUDColor.amber(isDark: isDark) }
        return isDark ? Color(hex: 0x34D399) : Color(hex: 0x22B573)
    }

    private func quotaHaloLayer(fraction: Double) -> some View {
        let clamped = max(0.02, min(1.0, fraction))
        let startTrim = max(0.0, 1.0 - clamped)
        let tone = haloColor(for: clamped)

        return ZStack {
            TopLeftRoundedRectShape(cornerRadius: cornerRadius)
                .stroke(
                    isDark ? Color.white.opacity(0.14) : Color.gray.opacity(0.24),
                    style: StrokeStyle(lineWidth: 1.75, lineCap: .round)
                )

            TopLeftRoundedRectShape(cornerRadius: cornerRadius)
                .trim(from: startTrim, to: 1.0)
                .stroke(
                    tone.opacity(isDark ? 0.38 : 0.30),
                    style: StrokeStyle(lineWidth: 5.5, lineCap: .round)
                )
                .blur(radius: 3.0)

            TopLeftRoundedRectShape(cornerRadius: cornerRadius)
                .trim(from: startTrim, to: 1.0)
                .stroke(
                    LinearGradient(
                        colors: [tone.opacity(0.95), tone, tone.opacity(0.88)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: 1.9, lineCap: .round)
                )
        }
        .frame(width: cardRect.width, height: cardRect.height)
        .position(x: cardRect.midX, y: cardRect.midY)
    }

    private var neutralSeasonalBorderLayer: some View {
        let tint = Color(rgba: palette.ambientBorderTint)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return ZStack {
            shape.stroke(tint.opacity(0.24), lineWidth: 4.0).blur(radius: 2.5)
            shape.stroke(tint.opacity(0.75), lineWidth: 1.45)
        }
        .frame(width: cardRect.width, height: cardRect.height)
        .position(x: cardRect.midX, y: cardRect.midY)
    }

    private var workingBeamLayer: some View {
        Group {
            if let fixed = staticPhase {
                beamStroke(phase: fixed)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                    let angle = (timeline.date.timeIntervalSinceReferenceDate * 145.0).truncatingRemainder(dividingBy: 360.0)
                    beamStroke(phase: angle)
                }
            }
        }
        .frame(width: cardRect.width, height: cardRect.height)
        .position(x: cardRect.midX, y: cardRect.midY)
    }

    private func beamStroke(phase: Double) -> some View {
        let colors = palette.workingBeamColors.map { Color(rgba: $0) }
        let gradient = AngularGradient(
            gradient: Gradient(stops: [
                .init(color: colors[0].opacity(0.10), location: 0.0),
                .init(color: colors[0].opacity(0.45), location: 0.45),
                .init(color: colors[min(1, colors.count - 1)], location: 0.72),
                .init(color: Color.white.opacity(0.95), location: 0.88),
                .init(color: colors[min(2, colors.count - 1)], location: 0.94),
                .init(color: colors[0].opacity(0.10), location: 1.0)
            ]),
            center: .center,
            angle: .degrees(phase)
        )
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return ZStack {
            shape.stroke(gradient, lineWidth: 5.5).blur(radius: 3.5).opacity(0.62)
            shape.stroke(gradient, lineWidth: 2.15)
        }
    }
}

struct TopLeftRoundedRectShape: Shape {
    var cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = min(cornerRadius, min(rect.width, rect.height) * 0.5)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        return p
    }
}
