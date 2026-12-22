import Foundation

/// Pure RGBA color descriptor (zero AppKit/SwiftUI dependency so Core stays cleanly testable).
public struct RGBAColor: Equatable, Sendable, Codable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public init(hex: UInt32, alpha: Double = 1.0) {
        self.r = Double((hex >> 16) & 0xFF) / 255.0
        self.g = Double((hex >> 8) & 0xFF) / 255.0
        self.b = Double(hex & 0xFF) / 255.0
        self.a = alpha
    }

    public func withAlpha(_ alpha: Double) -> RGBAColor {
        RGBAColor(r: r, g: g, b: b, a: alpha)
    }

    public func blended(with other: RGBAColor, ratio t: Double) -> RGBAColor {
        let clamped = max(0, min(1, t))
        return RGBAColor(
            r: r + (other.r - r) * clamped,
            g: g + (other.g - g) * clamped,
            b: b + (other.b - b) * clamped,
            a: a + (other.a - a) * clamped
        )
    }
}

public enum Season: String, CaseIterable, Codable, Sendable, Identifiable {
    case spring
    case summer
    case autumn
    case winter

    public var id: String { rawValue }

    public var zhName: String {
        switch self {
        case .spring: return "春"
        case .summer: return "夏"
        case .autumn: return "秋"
        case .winter: return "冬"
        }
    }

    public var zhPoeticName: String {
        switch self {
        case .spring: return "春 · 落樱微风"
        case .summer: return "夏 · 清荷萤露"
        case .autumn: return "秋 · 霜枫银杏"
        case .winter: return "冬 · 晴雪冰晶"
        }
    }

    public var enName: String {
        switch self {
        case .spring: return "Spring"
        case .summer: return "Summer"
        case .autumn: return "Autumn"
        case .winter: return "Winter"
        }
    }

    /// Resolves natural meteorological season from calendar month (Northern Hemisphere).
    public static func from(date: Date, calendar: Calendar = .current) -> Season {
        let month = calendar.component(.month, from: date)
        switch month {
        case 3, 4, 5: return .spring
        case 6, 7, 8: return .summer
        case 9, 10, 11: return .autumn
        default: return .winter
        }
    }
}

public enum Daypart: String, CaseIterable, Codable, Sendable, Identifiable {
    case dawn      // 05:00 - 08:59 晨曦
    case daylight  // 09:00 - 16:59 白昼
    case dusk      // 17:00 - 19:59 暮霞
    case night     // 20:00 - 04:59 星夜

    public var id: String { rawValue }

    public var zhName: String {
        switch self {
        case .dawn: return "晨曦"
        case .daylight: return "白昼"
        case .dusk: return "暮霞"
        case .night: return "星夜"
        }
    }

    public var enName: String {
        switch self {
        case .dawn: return "Dawn"
        case .daylight: return "Daylight"
        case .dusk: return "Dusk"
        case .night: return "Night"
        }
    }

    public var timeRangeText: String {
        switch self {
        case .dawn: return "05:00–08:59"
        case .daylight: return "09:00–16:59"
        case .dusk: return "17:00–19:59"
        case .night: return "20:00–04:59"
        }
    }

    public static func from(date: Date, calendar: Calendar = .current) -> Daypart {
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 5 ... 8: return .dawn
        case 9 ... 16: return .daylight
        case 17 ... 19: return .dusk
        default: return .night
        }
    }
}

/// Handcrafted visual palette for one of the 16 (Season × Daypart) living moods.
public struct SeasonalAtmospherePalette: Equatable, Sendable {
    public let season: Season
    public let daypart: Daypart
    public let title: String
    public let subtitle: String

    // Top ridge sculpted layers
    public let ridgeBack: RGBAColor
    public let ridgeFront: RGBAColor
    public let ridgeHighlight: RGBAColor
    public let ridgeShadow: RGBAColor

    // Inner corner botanical / crystalline vignette
    public let cornerMist: RGBAColor
    public let cornerFiligreePrimary: RGBAColor
    public let cornerFiligreeSecondary: RGBAColor

    // Micro-ornament accents (blossoms, dew, maple/ginkgo, snow sparkles)
    public let accentPrimary: RGBAColor
    public let accentSecondary: RGBAColor
    public let particleColor: RGBAColor
    public let particleGlow: RGBAColor

    // Luminous halo & working beam harmonic colors
    public let ambientBorderTint: RGBAColor
    public let workingBeamColors: [RGBAColor]

    // Subtle atmosphere intensity controls
    public let isLuminousNight: Bool
    public let starDensity: Double

    public static func resolve(season: Season, daypart: Daypart) -> SeasonalAtmospherePalette {
        switch (season, daypart) {
        // MARK: - SPRING (落樱微风)
        case (.spring, .dawn):
            return SeasonalAtmospherePalette(
                season: .spring, daypart: .dawn,
                title: "春 · 晨樱破晓", subtitle: "玫瑰晨雾与初绽樱瓣",
                ridgeBack: RGBAColor(hex: 0xF7B8C8, alpha: 0.52),
                ridgeFront: RGBAColor(hex: 0xFFE5EC, alpha: 0.78),
                ridgeHighlight: RGBAColor(hex: 0xFFF4D9, alpha: 0.92),
                ridgeShadow: RGBAColor(hex: 0xE79BB2, alpha: 0.28),
                cornerMist: RGBAColor(hex: 0xFCDCE6, alpha: 0.34),
                cornerFiligreePrimary: RGBAColor(hex: 0xE88CA8, alpha: 0.50),
                cornerFiligreeSecondary: RGBAColor(hex: 0x7BC496, alpha: 0.44),
                accentPrimary: RGBAColor(hex: 0xF59FB8, alpha: 0.88),
                accentSecondary: RGBAColor(hex: 0xFFDF9E, alpha: 0.85),
                particleColor: RGBAColor(hex: 0xFFD6E4, alpha: 0.88),
                particleGlow: RGBAColor(hex: 0xFFE5B4, alpha: 0.45),
                ambientBorderTint: RGBAColor(hex: 0xF299B4, alpha: 0.45),
                workingBeamColors: [RGBAColor(hex: 0xF598B5), RGBAColor(hex: 0xFFD599), RGBAColor(hex: 0x7FD1A0), RGBAColor(hex: 0xF598B5)],
                isLuminousNight: false, starDensity: 0.0
            )
        case (.spring, .daylight):
            return SeasonalAtmospherePalette(
                season: .spring, daypart: .daylight,
                title: "春 · 晴樱微风", subtitle: "清透粉樱与嫩芽新绿",
                ridgeBack: RGBAColor(hex: 0xF4ABC4, alpha: 0.46),
                ridgeFront: RGBAColor(hex: 0xFFF1F6, alpha: 0.82),
                ridgeHighlight: RGBAColor(hex: 0xFFFFFF, alpha: 0.95),
                ridgeShadow: RGBAColor(hex: 0xDD8EA9, alpha: 0.24),
                cornerMist: RGBAColor(hex: 0xFCE4EE, alpha: 0.30),
                cornerFiligreePrimary: RGBAColor(hex: 0xE57EA3, alpha: 0.46),
                cornerFiligreeSecondary: RGBAColor(hex: 0x62B87F, alpha: 0.42),
                accentPrimary: RGBAColor(hex: 0xF7A4C0, alpha: 0.92),
                accentSecondary: RGBAColor(hex: 0x80CE98, alpha: 0.82),
                particleColor: RGBAColor(hex: 0xFFC2D7, alpha: 0.88),
                particleGlow: RGBAColor(hex: 0xFFFFFF, alpha: 0.40),
                ambientBorderTint: RGBAColor(hex: 0xEC8FB2, alpha: 0.36),
                workingBeamColors: [RGBAColor(hex: 0xF48FB1), RGBAColor(hex: 0x66BB6A), RGBAColor(hex: 0x81D4FA), RGBAColor(hex: 0xF48FB1)],
                isLuminousNight: false, starDensity: 0.0
            )
        case (.spring, .dusk):
            return SeasonalAtmospherePalette(
                season: .spring, daypart: .dusk,
                title: "春 · 暮樱晚霞", subtitle: "绯红落日与紫霞樱吹雪",
                ridgeBack: RGBAColor(hex: 0xD18AB2, alpha: 0.56),
                ridgeFront: RGBAColor(hex: 0xFBD2C4, alpha: 0.78),
                ridgeHighlight: RGBAColor(hex: 0xFFD996, alpha: 0.90),
                ridgeShadow: RGBAColor(hex: 0xA86996, alpha: 0.30),
                cornerMist: RGBAColor(hex: 0xF2C6D8, alpha: 0.34),
                cornerFiligreePrimary: RGBAColor(hex: 0xD97698, alpha: 0.52),
                cornerFiligreeSecondary: RGBAColor(hex: 0xE6A16B, alpha: 0.46),
                accentPrimary: RGBAColor(hex: 0xF596A8, alpha: 0.90),
                accentSecondary: RGBAColor(hex: 0xFBC37A, alpha: 0.86),
                particleColor: RGBAColor(hex: 0xFFC0CC, alpha: 0.88),
                particleGlow: RGBAColor(hex: 0xFFB870, alpha: 0.48),
                ambientBorderTint: RGBAColor(hex: 0xE28BA8, alpha: 0.45),
                workingBeamColors: [RGBAColor(hex: 0xEC7EA1), RGBAColor(hex: 0xFFB26B), RGBAColor(hex: 0xB983D6), RGBAColor(hex: 0xEC7EA1)],
                isLuminousNight: false, starDensity: 0.18
            )
        case (.spring, .night):
            return SeasonalAtmospherePalette(
                season: .spring, daypart: .night,
                title: "春 · 月下夜樱", subtitle: "静谧月华与银粉夜樱",
                ridgeBack: RGBAColor(hex: 0x4E5488, alpha: 0.62),
                ridgeFront: RGBAColor(hex: 0xA99AC8, alpha: 0.68),
                ridgeHighlight: RGBAColor(hex: 0xF6D9EB, alpha: 0.88),
                ridgeShadow: RGBAColor(hex: 0x2F355C, alpha: 0.38),
                cornerMist: RGBAColor(hex: 0x9C8EC4, alpha: 0.28),
                cornerFiligreePrimary: RGBAColor(hex: 0xDCA8CC, alpha: 0.54),
                cornerFiligreeSecondary: RGBAColor(hex: 0x8BA6DC, alpha: 0.44),
                accentPrimary: RGBAColor(hex: 0xF2BAD9, alpha: 0.88),
                accentSecondary: RGBAColor(hex: 0xC6D7FF, alpha: 0.82),
                particleColor: RGBAColor(hex: 0xF6D2E7, alpha: 0.86),
                particleGlow: RGBAColor(hex: 0xA8B8FF, alpha: 0.55),
                ambientBorderTint: RGBAColor(hex: 0x9888CC, alpha: 0.46),
                workingBeamColors: [RGBAColor(hex: 0xE89FC8), RGBAColor(hex: 0x7A9BFF), RGBAColor(hex: 0xB894F6), RGBAColor(hex: 0xE89FC8)],
                isLuminousNight: true, starDensity: 0.65
            )

        // MARK: - SUMMER (清荷萤露)
        case (.summer, .dawn):
            return SeasonalAtmospherePalette(
                season: .summer, daypart: .dawn,
                title: "夏 · 晨露清荷", subtitle: "薄荷青波与晓光露珠",
                ridgeBack: RGBAColor(hex: 0x8CD5C8, alpha: 0.50),
                ridgeFront: RGBAColor(hex: 0xDCF7F0, alpha: 0.78),
                ridgeHighlight: RGBAColor(hex: 0xFFF4CE, alpha: 0.92),
                ridgeShadow: RGBAColor(hex: 0x5AB3A4, alpha: 0.25),
                cornerMist: RGBAColor(hex: 0xC9F2E8, alpha: 0.30),
                cornerFiligreePrimary: RGBAColor(hex: 0x45A88E, alpha: 0.48),
                cornerFiligreeSecondary: RGBAColor(hex: 0x73C6D9, alpha: 0.44),
                accentPrimary: RGBAColor(hex: 0x62C9AE, alpha: 0.88),
                accentSecondary: RGBAColor(hex: 0xFFE39E, alpha: 0.86),
                particleColor: RGBAColor(hex: 0xD2FFF2, alpha: 0.88),
                particleGlow: RGBAColor(hex: 0xFFEEAD, alpha: 0.52),
                ambientBorderTint: RGBAColor(hex: 0x5EC4AD, alpha: 0.42),
                workingBeamColors: [RGBAColor(hex: 0x3EC9A7), RGBAColor(hex: 0x67D2F2), RGBAColor(hex: 0xFFE082), RGBAColor(hex: 0x3EC9A7)],
                isLuminousNight: false, starDensity: 0.0
            )
        case (.summer, .daylight):
            return SeasonalAtmospherePalette(
                season: .summer, daypart: .daylight,
                title: "夏 · 碧波晴荷", subtitle: "清透翡翠水纹与日光焦散",
                ridgeBack: RGBAColor(hex: 0x6BC9C0, alpha: 0.48),
                ridgeFront: RGBAColor(hex: 0xD9F7F7, alpha: 0.80),
                ridgeHighlight: RGBAColor(hex: 0xFFFFFF, alpha: 0.96),
                ridgeShadow: RGBAColor(hex: 0x42A8A8, alpha: 0.24),
                cornerMist: RGBAColor(hex: 0xC6F2EC, alpha: 0.28),
                cornerFiligreePrimary: RGBAColor(hex: 0x2F9F8A, alpha: 0.45),
                cornerFiligreeSecondary: RGBAColor(hex: 0x49B6D6, alpha: 0.44),
                accentPrimary: RGBAColor(hex: 0x4CC2AD, alpha: 0.90),
                accentSecondary: RGBAColor(hex: 0x72D3F0, alpha: 0.85),
                particleColor: RGBAColor(hex: 0xE6FFFF, alpha: 0.88),
                particleGlow: RGBAColor(hex: 0x7BE8D8, alpha: 0.42),
                ambientBorderTint: RGBAColor(hex: 0x3DB9A4, alpha: 0.36),
                workingBeamColors: [RGBAColor(hex: 0x26C6DA), RGBAColor(hex: 0x2ECC71), RGBAColor(hex: 0x4FC3F7), RGBAColor(hex: 0x26C6DA)],
                isLuminousNight: false, starDensity: 0.0
            )
        case (.summer, .dusk):
            return SeasonalAtmospherePalette(
                season: .summer, daypart: .dusk,
                title: "夏 · 晚风初萤", subtitle: "橘金湖光与初现流萤",
                ridgeBack: RGBAColor(hex: 0x5B98A8, alpha: 0.54),
                ridgeFront: RGBAColor(hex: 0xF5D2AC, alpha: 0.72),
                ridgeHighlight: RGBAColor(hex: 0xFFE08C, alpha: 0.92),
                ridgeShadow: RGBAColor(hex: 0x3D6E82, alpha: 0.30),
                cornerMist: RGBAColor(hex: 0xBCE3DC, alpha: 0.28),
                cornerFiligreePrimary: RGBAColor(hex: 0x3E998B, alpha: 0.50),
                cornerFiligreeSecondary: RGBAColor(hex: 0xE8A85A, alpha: 0.48),
                accentPrimary: RGBAColor(hex: 0xF2C95D, alpha: 0.92),
                accentSecondary: RGBAColor(hex: 0x5CC2B0, alpha: 0.82),
                particleColor: RGBAColor(hex: 0xFFE678, alpha: 0.95),
                particleGlow: RGBAColor(hex: 0xB8F25A, alpha: 0.65),
                ambientBorderTint: RGBAColor(hex: 0x62B3A4, alpha: 0.44),
                workingBeamColors: [RGBAColor(hex: 0x4DB6AC), RGBAColor(hex: 0xFFD54F), RGBAColor(hex: 0xFF8A65), RGBAColor(hex: 0x4DB6AC)],
                isLuminousNight: true, starDensity: 0.22
            )
        case (.summer, .night):
            return SeasonalAtmospherePalette(
                season: .summer, daypart: .night,
                title: "夏 · 星潭流萤", subtitle: "青黛荷塘与暖金萤火微光",
                ridgeBack: RGBAColor(hex: 0x245668, alpha: 0.64),
                ridgeFront: RGBAColor(hex: 0x4F8D9A, alpha: 0.66),
                ridgeHighlight: RGBAColor(hex: 0xB9F2E4, alpha: 0.85),
                ridgeShadow: RGBAColor(hex: 0x163846, alpha: 0.40),
                cornerMist: RGBAColor(hex: 0x4A98A0, alpha: 0.26),
                cornerFiligreePrimary: RGBAColor(hex: 0x67C4B4, alpha: 0.50),
                cornerFiligreeSecondary: RGBAColor(hex: 0xD6E874, alpha: 0.46),
                accentPrimary: RGBAColor(hex: 0xE8F568, alpha: 0.95),
                accentSecondary: RGBAColor(hex: 0x68D6C6, alpha: 0.84),
                particleColor: RGBAColor(hex: 0xF2FF7A, alpha: 0.96),
                particleGlow: RGBAColor(hex: 0xB8F542, alpha: 0.78),
                ambientBorderTint: RGBAColor(hex: 0x4AA89E, alpha: 0.46),
                workingBeamColors: [RGBAColor(hex: 0x26C6DA), RGBAColor(hex: 0xDCE775), RGBAColor(hex: 0x4DD0E1), RGBAColor(hex: 0x26C6DA)],
                isLuminousNight: true, starDensity: 0.72
            )

        // MARK: - AUTUMN (霜枫银杏)
        case (.autumn, .dawn):
            return SeasonalAtmospherePalette(
                season: .autumn, daypart: .dawn,
                title: "秋 · 晓霜银杏", subtitle: "轻霜晨岚与浅金银杏",
                ridgeBack: RGBAColor(hex: 0xE6B980, alpha: 0.56),
                ridgeFront: RGBAColor(hex: 0xFDF0DC, alpha: 0.86),
                ridgeHighlight: RGBAColor(hex: 0xFFF9E8, alpha: 0.96),
                ridgeShadow: RGBAColor(hex: 0xC98D56, alpha: 0.28),
                cornerMist: RGBAColor(hex: 0xF9E3C6, alpha: 0.36),
                cornerFiligreePrimary: RGBAColor(hex: 0xD48A42, alpha: 0.52),
                cornerFiligreeSecondary: RGBAColor(hex: 0xC95F46, alpha: 0.44),
                accentPrimary: RGBAColor(hex: 0xDE6245, alpha: 0.90),
                accentSecondary: RGBAColor(hex: 0xF5C256, alpha: 0.92),
                particleColor: RGBAColor(hex: 0xF6C667, alpha: 0.90),
                particleGlow: RGBAColor(hex: 0xFFE8B0, alpha: 0.46),
                ambientBorderTint: RGBAColor(hex: 0xE09C52, alpha: 0.42),
                workingBeamColors: [RGBAColor(hex: 0xF5B041), RGBAColor(hex: 0xE67E22), RGBAColor(hex: 0xF7DC6F), RGBAColor(hex: 0xF5B041)],
                isLuminousNight: false, starDensity: 0.0
            )
        case (.autumn, .daylight):
            return SeasonalAtmospherePalette(
                season: .autumn, daypart: .daylight,
                title: "秋 · 晴枫金杏", subtitle: "明朗暖金与丹红枫叶",
                ridgeBack: RGBAColor(hex: 0xE6A756, alpha: 0.50),
                ridgeFront: RGBAColor(hex: 0xFDEBD0, alpha: 0.82),
                ridgeHighlight: RGBAColor(hex: 0xFFF9E6, alpha: 0.95),
                ridgeShadow: RGBAColor(hex: 0xC4793B, alpha: 0.26),
                cornerMist: RGBAColor(hex: 0xF9DEC0, alpha: 0.30),
                cornerFiligreePrimary: RGBAColor(hex: 0xD67638, alpha: 0.48),
                cornerFiligreeSecondary: RGBAColor(hex: 0xC94C38, alpha: 0.45),
                accentPrimary: RGBAColor(hex: 0xE55B3C, alpha: 0.90),
                accentSecondary: RGBAColor(hex: 0xF2B830, alpha: 0.92),
                particleColor: RGBAColor(hex: 0xE8743B, alpha: 0.90),
                particleGlow: RGBAColor(hex: 0xFFD97D, alpha: 0.42),
                ambientBorderTint: RGBAColor(hex: 0xDE8B3E, alpha: 0.38),
                workingBeamColors: [RGBAColor(hex: 0xF39C12), RGBAColor(hex: 0xE74C3C), RGBAColor(hex: 0xF4D03F), RGBAColor(hex: 0xF39C12)],
                isLuminousNight: false, starDensity: 0.0
            )
        case (.autumn, .dusk):
            return SeasonalAtmospherePalette(
                season: .autumn, daypart: .dusk,
                title: "秋 · 残阳染枫", subtitle: "琥珀斜阳与绛紫暮云",
                ridgeBack: RGBAColor(hex: 0xB86258, alpha: 0.58),
                ridgeFront: RGBAColor(hex: 0xF5B689, alpha: 0.78),
                ridgeHighlight: RGBAColor(hex: 0xFFD678, alpha: 0.94),
                ridgeShadow: RGBAColor(hex: 0x8A3E44, alpha: 0.34),
                cornerMist: RGBAColor(hex: 0xF0BA9E, alpha: 0.34),
                cornerFiligreePrimary: RGBAColor(hex: 0xCC543E, alpha: 0.54),
                cornerFiligreeSecondary: RGBAColor(hex: 0xE69C45, alpha: 0.50),
                accentPrimary: RGBAColor(hex: 0xD9483B, alpha: 0.92),
                accentSecondary: RGBAColor(hex: 0xF7B74A, alpha: 0.90),
                particleColor: RGBAColor(hex: 0xF28444, alpha: 0.90),
                particleGlow: RGBAColor(hex: 0xFFC25C, alpha: 0.52),
                ambientBorderTint: RGBAColor(hex: 0xD97148, alpha: 0.46),
                workingBeamColors: [RGBAColor(hex: 0xE65100), RGBAColor(hex: 0xFFB300), RGBAColor(hex: 0xAD4F87), RGBAColor(hex: 0xE65100)],
                isLuminousNight: false, starDensity: 0.20
            )
        case (.autumn, .night):
            return SeasonalAtmospherePalette(
                season: .autumn, daypart: .night,
                title: "秋 · 霜月寒枫", subtitle: "清冷秋月与暖灯琥珀叶",
                ridgeBack: RGBAColor(hex: 0x444B70, alpha: 0.64),
                ridgeFront: RGBAColor(hex: 0x8F7D8E, alpha: 0.66),
                ridgeHighlight: RGBAColor(hex: 0xF5D9A6, alpha: 0.88),
                ridgeShadow: RGBAColor(hex: 0x262B45, alpha: 0.40),
                cornerMist: RGBAColor(hex: 0x9C8178, alpha: 0.28),
                cornerFiligreePrimary: RGBAColor(hex: 0xD9965B, alpha: 0.52),
                cornerFiligreeSecondary: RGBAColor(hex: 0x8DA2CC, alpha: 0.44),
                accentPrimary: RGBAColor(hex: 0xEB9F54, alpha: 0.90),
                accentSecondary: RGBAColor(hex: 0xD96552, alpha: 0.85),
                particleColor: RGBAColor(hex: 0xF5BE73, alpha: 0.88),
                particleGlow: RGBAColor(hex: 0xFFCE7A, alpha: 0.56),
                ambientBorderTint: RGBAColor(hex: 0xB8825C, alpha: 0.46),
                workingBeamColors: [RGBAColor(hex: 0xEB984E), RGBAColor(hex: 0x5C6BC0), RGBAColor(hex: 0xF5CBA7), RGBAColor(hex: 0xEB984E)],
                isLuminousNight: true, starDensity: 0.68
            )

        // MARK: - WINTER (晴雪冰晶 — 致敬并超越原图冰雪质感)
        case (.winter, .dawn):
            return SeasonalAtmospherePalette(
                season: .winter, daypart: .dawn,
                title: "冬 · 晨雪初霁", subtitle: "冰蓝雪脊与玫瑰金晓霜",
                ridgeBack: RGBAColor(hex: 0xA8C8EE, alpha: 0.62),
                ridgeFront: RGBAColor(hex: 0xF6F4FA, alpha: 0.86),
                ridgeHighlight: RGBAColor(hex: 0xFFEBD6, alpha: 0.96),
                ridgeShadow: RGBAColor(hex: 0x86A5D6, alpha: 0.30),
                cornerMist: RGBAColor(hex: 0xDCEAF8, alpha: 0.38),
                cornerFiligreePrimary: RGBAColor(hex: 0x7BAAD9, alpha: 0.56),
                cornerFiligreeSecondary: RGBAColor(hex: 0xE6B0C0, alpha: 0.44),
                accentPrimary: RGBAColor(hex: 0xD2EAFF, alpha: 0.92),
                accentSecondary: RGBAColor(hex: 0xFFE2C4, alpha: 0.88),
                particleColor: RGBAColor(hex: 0xFFFFFF, alpha: 0.92),
                particleGlow: RGBAColor(hex: 0xFFD9C2, alpha: 0.48),
                ambientBorderTint: RGBAColor(hex: 0x89B9E8, alpha: 0.44),
                workingBeamColors: [RGBAColor(hex: 0x64B5F6), RGBAColor(hex: 0xF8BBD0), RGBAColor(hex: 0x80DEEA), RGBAColor(hex: 0x64B5F6)],
                isLuminousNight: false, starDensity: 0.08
            )
        case (.winter, .daylight):
            return SeasonalAtmospherePalette(
                season: .winter, daypart: .daylight,
                title: "冬 · 晴雪冰晶", subtitle: "清冽蓝白雪丘与分形冰霜窗花",
                ridgeBack: RGBAColor(hex: 0x8ABCF0, alpha: 0.62),
                ridgeFront: RGBAColor(hex: 0xEBF5FF, alpha: 0.88),
                ridgeHighlight: RGBAColor(hex: 0xFFFFFF, alpha: 0.98),
                ridgeShadow: RGBAColor(hex: 0x6D9FD8, alpha: 0.30),
                cornerMist: RGBAColor(hex: 0xCFE8FA, alpha: 0.42),
                cornerFiligreePrimary: RGBAColor(hex: 0x6CA4D6, alpha: 0.58),
                cornerFiligreeSecondary: RGBAColor(hex: 0x99CCE8, alpha: 0.52),
                accentPrimary: RGBAColor(hex: 0xB8E0FF, alpha: 0.94),
                accentSecondary: RGBAColor(hex: 0xFFFFFF, alpha: 0.92),
                particleColor: RGBAColor(hex: 0xFFFFFF, alpha: 0.92),
                particleGlow: RGBAColor(hex: 0x9AD4FF, alpha: 0.48),
                ambientBorderTint: RGBAColor(hex: 0x76B2E8, alpha: 0.40),
                workingBeamColors: [RGBAColor(hex: 0x42A5F5), RGBAColor(hex: 0x26C6DA), RGBAColor(hex: 0x34C759), RGBAColor(hex: 0x42A5F5)],
                isLuminousNight: false, starDensity: 0.0
            )
        case (.winter, .dusk):
            return SeasonalAtmospherePalette(
                season: .winter, daypart: .dusk,
                title: "冬 · 暮雪霞冰", subtitle: "冰紫暮雪与落日金边棱霜",
                ridgeBack: RGBAColor(hex: 0x8D96CE, alpha: 0.64),
                ridgeFront: RGBAColor(hex: 0xEBDDF4, alpha: 0.84),
                ridgeHighlight: RGBAColor(hex: 0xFFDAB0, alpha: 0.94),
                ridgeShadow: RGBAColor(hex: 0x6A71A8, alpha: 0.34),
                cornerMist: RGBAColor(hex: 0xD8D4F0, alpha: 0.38),
                cornerFiligreePrimary: RGBAColor(hex: 0x7D8CC8, alpha: 0.56),
                cornerFiligreeSecondary: RGBAColor(hex: 0xE6A88A, alpha: 0.46),
                accentPrimary: RGBAColor(hex: 0xD4D8FF, alpha: 0.92),
                accentSecondary: RGBAColor(hex: 0xFFD0A0, alpha: 0.88),
                particleColor: RGBAColor(hex: 0xFFF2FA, alpha: 0.92),
                particleGlow: RGBAColor(hex: 0xD4B5FF, alpha: 0.54),
                ambientBorderTint: RGBAColor(hex: 0x8C95D4, alpha: 0.46),
                workingBeamColors: [RGBAColor(hex: 0x7E57C2), RGBAColor(hex: 0xFFAB91), RGBAColor(hex: 0x64B5F6), RGBAColor(hex: 0x7E57C2)],
                isLuminousNight: false, starDensity: 0.25
            )
        case (.winter, .night):
            return SeasonalAtmospherePalette(
                season: .winter, daypart: .night,
                title: "冬 · 极夜星雪", subtitle: "深靛极光月雪与冷冽星晶",
                ridgeBack: RGBAColor(hex: 0x3A588C, alpha: 0.72),
                ridgeFront: RGBAColor(hex: 0x91B9E8, alpha: 0.74),
                ridgeHighlight: RGBAColor(hex: 0xE0F4FF, alpha: 0.94),
                ridgeShadow: RGBAColor(hex: 0x1E3359, alpha: 0.44),
                cornerMist: RGBAColor(hex: 0x7AAAE0, alpha: 0.32),
                cornerFiligreePrimary: RGBAColor(hex: 0x8AC4F5, alpha: 0.58),
                cornerFiligreeSecondary: RGBAColor(hex: 0x6BE0CE, alpha: 0.46),
                accentPrimary: RGBAColor(hex: 0xB8E6FF, alpha: 0.94),
                accentSecondary: RGBAColor(hex: 0x7DF5DC, alpha: 0.88),
                particleColor: RGBAColor(hex: 0xE6F7FF, alpha: 0.95),
                particleGlow: RGBAColor(hex: 0x6AD9FF, alpha: 0.68),
                ambientBorderTint: RGBAColor(hex: 0x5EA4E8, alpha: 0.50),
                workingBeamColors: [RGBAColor(hex: 0x4FC3F7), RGBAColor(hex: 0x64FFDA), RGBAColor(hex: 0x7C4DFF), RGBAColor(hex: 0x4FC3F7)],
                isLuminousNight: true, starDensity: 0.82
            )
        }
    }
}

public enum SeasonOverride: String, CaseIterable, Codable, Sendable, Identifiable {
    case auto
    case spring
    case summer
    case autumn
    case winter

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .auto: return "自动（随月份）"
        case .spring: return "春 · 落樱微风"
        case .summer: return "夏 · 清荷萤露"
        case .autumn: return "秋 · 霜枫银杏"
        case .winter: return "冬 · 晴雪冰晶"
        }
    }

    public func resolve(date: Date = Date(), calendar: Calendar = .current) -> Season {
        switch self {
        case .auto: return Season.from(date: date, calendar: calendar)
        case .spring: return .spring
        case .summer: return .summer
        case .autumn: return .autumn
        case .winter: return .winter
        }
    }
}

public enum DaypartOverride: String, CaseIterable, Codable, Sendable, Identifiable {
    case auto
    case dawn
    case daylight
    case dusk
    case night

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .auto: return "自动（随早晚）"
        case .dawn: return "晨曦 (05:00–08:59)"
        case .daylight: return "白昼 (09:00–16:59)"
        case .dusk: return "暮霞 (17:00–19:59)"
        case .night: return "星夜 (20:00–04:59)"
        }
    }

    public func resolve(date: Date = Date(), calendar: Calendar = .current) -> Daypart {
        switch self {
        case .auto: return Daypart.from(date: date, calendar: calendar)
        case .dawn: return .dawn
        case .daylight: return .daylight
        case .dusk: return .dusk
        case .night: return .night
        }
    }
}

public enum AtmosphereIntensity: String, CaseIterable, Codable, Sendable, Identifiable {
    case subtle
    case balanced
    case lush

    public var id: String { rawValue }

    public var opacityMultiplier: Double {
        switch self {
        case .subtle: return 0.70
        case .balanced: return 1.0
        case .lush: return 1.28
        }
    }

    public var particleCountMultiplier: Double {
        switch self {
        case .subtle: return 0.55
        case .balanced: return 1.0
        case .lush: return 1.5
        }
    }
}

public enum AppLanguage: String, CaseIterable, Codable, Sendable, Identifiable {
    case auto
    case zhHans = "zh-Hans"
    case en
    case ja
    case ko
    case zhHant = "zh-Hant"

    public var id: String { rawValue }

    public var nativeDisplayName: String {
        switch self {
        case .auto: return "Auto / 自动"
        case .zhHans: return "简体中文"
        case .en: return "English"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .zhHant: return "繁體中文"
        }
    }

    public func resolvedCode() -> String {
        if self != .auto { return rawValue }
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
        if preferred.hasPrefix("zh-hant") || preferred.hasPrefix("zh-tw") || preferred.hasPrefix("zh-hk") {
            return AppLanguage.zhHant.rawValue
        }
        if preferred.hasPrefix("zh") { return AppLanguage.zhHans.rawValue }
        if preferred.hasPrefix("ja") { return AppLanguage.ja.rawValue }
        if preferred.hasPrefix("ko") { return AppLanguage.ko.rawValue }
        return AppLanguage.en.rawValue
    }
}

public enum SurfaceAppearanceMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case auto
    case light
    case dark

    public var id: String { rawValue }
}

public struct HUDPreferences: Equatable, Codable, Sendable {
    public var enabled: Bool = true
    public var showSeasonalAtmosphere: Bool = true
    public var animateParticles: Bool = true
    public var atmosphereIntensity: AtmosphereIntensity = .balanced
    public var surfaceAppearance: SurfaceAppearanceMode = .auto
    public var showQuotaHalo: Bool = true
    public var showWorkingBeam: Bool = true
    public var showGitBar: Bool = true
    public var seasonOverride: SeasonOverride = .auto
    public var daypartOverride: DaypartOverride = .auto
    public var language: AppLanguage = .auto
    public var currencyIsCNY: Bool = true
    public var usdToCnyRate: Double = 7.25
    public var dismissedUpdateVersion: String = ""

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        self.showSeasonalAtmosphere = try c.decodeIfPresent(Bool.self, forKey: .showSeasonalAtmosphere) ?? true
        self.animateParticles = try c.decodeIfPresent(Bool.self, forKey: .animateParticles) ?? true
        self.atmosphereIntensity = try c.decodeIfPresent(AtmosphereIntensity.self, forKey: .atmosphereIntensity) ?? .balanced
        self.surfaceAppearance = try c.decodeIfPresent(SurfaceAppearanceMode.self, forKey: .surfaceAppearance) ?? .auto
        self.showQuotaHalo = try c.decodeIfPresent(Bool.self, forKey: .showQuotaHalo) ?? true
        self.showWorkingBeam = try c.decodeIfPresent(Bool.self, forKey: .showWorkingBeam) ?? true
        self.showGitBar = try c.decodeIfPresent(Bool.self, forKey: .showGitBar) ?? true
        self.seasonOverride = try c.decodeIfPresent(SeasonOverride.self, forKey: .seasonOverride) ?? .auto
        self.daypartOverride = try c.decodeIfPresent(DaypartOverride.self, forKey: .daypartOverride) ?? .auto
        self.language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .auto
        self.currencyIsCNY = try c.decodeIfPresent(Bool.self, forKey: .currencyIsCNY) ?? true
        self.usdToCnyRate = try c.decodeIfPresent(Double.self, forKey: .usdToCnyRate) ?? 7.25
        self.dismissedUpdateVersion = try c.decodeIfPresent(String.self, forKey: .dismissedUpdateVersion) ?? ""
    }

    public func resolvedPalette(at date: Date = Date(), calendar: Calendar = .current) -> SeasonalAtmospherePalette {
        let s = seasonOverride.resolve(date: date, calendar: calendar)
        let d = daypartOverride.resolve(date: date, calendar: calendar)
        return SeasonalAtmospherePalette.resolve(season: s, daypart: d)
    }
}
