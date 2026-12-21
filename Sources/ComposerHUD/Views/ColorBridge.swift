import ComposerHUDCore
import SwiftUI

extension Color {
    init(rgba: RGBAColor) {
        self.init(.sRGB, red: rgba.r, green: rgba.g, blue: rgba.b, opacity: rgba.a)
    }

    init(hex: UInt32, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

enum SemanticHUDColor {
    static let green = Color(hex: 0x1E8E52)
    static let brightGreen = Color(hex: 0x34D399)
    static let amber = Color(hex: 0xD97706)
    static let brightAmber = Color(hex: 0xFBBF24)
    static let coralRed = Color(hex: 0xDC2626)
    static let brightRed = Color(hex: 0xF87171)
    static let chartBlue = Color(hex: 0x2563EB)
    static let darkChartBlue = Color(hex: 0x60A5FA)
    static let chartGreen = Color(hex: 0x229954)
    static let darkChartGreen = Color(hex: 0x34D399)

    static func green(isDark: Bool) -> Color { isDark ? brightGreen : green }
    static func amber(isDark: Bool) -> Color { isDark ? brightAmber : amber }
    static func red(isDark: Bool) -> Color { isDark ? brightRed : coralRed }
    static func blue(isDark: Bool) -> Color { isDark ? darkChartBlue : chartBlue }

    static func contextTone(usedPercent: Double, isDark: Bool) -> Color {
        if usedPercent >= 85 { return red(isDark: isDark) }
        if usedPercent >= 70 { return amber(isDark: isDark) }
        return isDark ? Color.white.opacity(0.84) : Color(hex: 0x4B5563)
    }

    static func speedTone(tps: Double, isDark: Bool) -> Color {
        if tps >= 90 { return green(isDark: isDark) }
        if tps >= 40 { return isDark ? Color(hex: 0x2DD4BF) : Color(hex: 0x0F766E) }
        if tps > 0 { return amber(isDark: isDark) }
        return isDark ? Color.white.opacity(0.68) : Color(hex: 0x525866)
    }

    static func quotaTone(remainingPct: Int, isDark: Bool) -> Color {
        if remainingPct < 20 { return red(isDark: isDark) }
        if remainingPct < 50 { return amber(isDark: isDark) }
        return green(isDark: isDark)
    }
}

/// Shared clean white/dark floating popover card chrome matching `card-composer.png`.
struct PopoverCardChrome<Content: View>: View {
    let width: CGFloat
    let isDark: Bool
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        content
            .frame(width: width, alignment: .leading)
            .background(
                shape.fill(isDark ? Color(hex: 0x1B1F27, alpha: 0.97) : Color(hex: 0xFFFFFF, alpha: 0.985))
            )
            .overlay(
                shape.strokeBorder(
                    isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.085),
                    lineWidth: 0.8
                )
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.48 : 0.14),
                radius: 20,
                x: 0,
                y: 8
            )
    }
}
