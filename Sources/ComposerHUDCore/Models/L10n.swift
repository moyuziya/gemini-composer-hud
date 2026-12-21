import Foundation

/// 5-language (zh-Hans, en, ja, ko, zh-Hant) localization registry for Gemini Composer HUD.
public enum HUDL10n {
    public static func t(
        _ lang: AppLanguage,
        zh: String,
        en: String,
        ja: String? = nil,
        ko: String? = nil,
        zhHant: String? = nil
    ) -> String {
        switch lang.resolvedCode() {
        case AppLanguage.zhHans.rawValue: return zh
        case AppLanguage.zhHant.rawValue: return zhHant ?? zh
        case AppLanguage.ja.rawValue: return ja ?? en
        case AppLanguage.ko.rawValue: return ko ?? en
        default: return en
        }
    }

    public static func seasonShort(_ season: SeasonOverride, lang: AppLanguage) -> String {
        switch season {
        case .auto: return t(lang, zh: "自动", en: "Auto", ja: "自動", ko: "자동", zhHant: "自動")
        case .spring: return t(lang, zh: "春", en: "Spring", ja: "春", ko: "봄", zhHant: "春")
        case .summer: return t(lang, zh: "夏", en: "Summer", ja: "夏", ko: "여름", zhHant: "夏")
        case .autumn: return t(lang, zh: "秋", en: "Autumn", ja: "秋", ko: "가을", zhHant: "秋")
        case .winter: return t(lang, zh: "冬", en: "Winter", ja: "冬", ko: "겨울", zhHant: "冬")
        }
    }

    public static func daypartShort(_ dp: DaypartOverride, lang: AppLanguage) -> String {
        switch dp {
        case .auto: return t(lang, zh: "自动", en: "Auto", ja: "自動", ko: "자동", zhHant: "自動")
        case .dawn: return t(lang, zh: "晨曦", en: "Dawn", ja: "暁", ko: "새벽", zhHant: "晨曦")
        case .daylight: return t(lang, zh: "白昼", en: "Day", ja: "昼", ko: "낮", zhHant: "白晝")
        case .dusk: return t(lang, zh: "暮霞", en: "Dusk", ja: "夕暮", ko: "노을", zhHant: "暮霞")
        case .night: return t(lang, zh: "星夜", en: "Night", ja: "夜", ko: "밤", zhHant: "星夜")
        }
    }

    public static func intensityLabel(_ intensity: AtmosphereIntensity, lang: AppLanguage) -> String {
        switch intensity {
        case .subtle: return t(lang, zh: "轻盈", en: "Subtle", ja: "控えめ", ko: "은은함", zhHant: "輕盈")
        case .balanced: return t(lang, zh: "标准", en: "Balanced", ja: "標準", ko: "표준", zhHant: "標準")
        case .lush: return t(lang, zh: "浓郁", en: "Lush", ja: "鮮やか", ko: "풍부함", zhHant: "濃郁")
        }
    }

    public static func paletteTitle(_ palette: SeasonalAtmospherePalette, lang: AppLanguage) -> String {
        let code = lang.resolvedCode()
        if code == AppLanguage.zhHans.rawValue { return palette.title }
        if code == AppLanguage.zhHant.rawValue { return palette.title }
        switch (palette.season, palette.daypart) {
        case (.spring, .dawn): return t(lang, zh: palette.title, en: "Spring · Sakura Dawn", ja: "春・朝桜の曙", ko: "봄 · 벚꽃 새벽")
        case (.spring, .daylight): return t(lang, zh: palette.title, en: "Spring · Blossom Breeze", ja: "春・晴桜そよ風", ko: "봄 · 벚꽃 산들바람")
        case (.spring, .dusk): return t(lang, zh: palette.title, en: "Spring · Sunset Petals", ja: "春・夕霞の桜", ko: "봄 · 노을 벚꽃")
        case (.spring, .night): return t(lang, zh: palette.title, en: "Spring · Moonlit Sakura", ja: "春・月下の夜桜", ko: "봄 · 달빛 밤벚꽃")
        case (.summer, .dawn): return t(lang, zh: palette.title, en: "Summer · Morning Dew", ja: "夏・朝露の青蓮", ko: "여름 · 아침 이슬")
        case (.summer, .daylight): return t(lang, zh: palette.title, en: "Summer · Jade Ripples", ja: "夏・碧波の蓮", ko: "여름 · 청록 물결")
        case (.summer, .dusk): return t(lang, zh: palette.title, en: "Summer · Twilight Fireflies", ja: "夏・夕風の初蛍", ko: "여름 · 저녁 반딧불")
        case (.summer, .night): return t(lang, zh: palette.title, en: "Summer · Starlit Fireflies", ja: "夏・星潭の蛍火", ko: "여름 · 별밤 반딧불")
        case (.autumn, .dawn): return t(lang, zh: palette.title, en: "Autumn · Frosty Ginkgo", ja: "秋・暁霜の銀杏", ko: "가을 · 새벽 은행")
        case (.autumn, .daylight): return t(lang, zh: palette.title, en: "Autumn · Maple & Ginkgo", ja: "秋・晴楓と金銀杏", ko: "가을 · 단풍과 은행")
        case (.autumn, .dusk): return t(lang, zh: palette.title, en: "Autumn · Amber Sunset", ja: "秋・残陽の紅葉", ko: "가을 · 노을 단풍")
        case (.autumn, .night): return t(lang, zh: palette.title, en: "Autumn · Moonlit Maple", ja: "秋・霜月の寒楓", ko: "가을 · 달빛 단풍")
        case (.winter, .dawn): return t(lang, zh: palette.title, en: "Winter · Rose Frost Dawn", ja: "冬・朝雪の初霽", ko: "겨울 · 새벽 서리눈")
        case (.winter, .daylight): return t(lang, zh: palette.title, en: "Winter · Snow & Frost", ja: "冬・晴雪の氷晶", ko: "겨울 · 설경과 서리")
        case (.winter, .dusk): return t(lang, zh: palette.title, en: "Winter · Violet Snow Dusk", ja: "冬・暮雪の霞氷", ko: "겨울 · 노을 설경")
        case (.winter, .night): return t(lang, zh: palette.title, en: "Winter · Aurora Snow", ja: "冬・極夜の星雪", ko: "겨울 · 오로라 설야")
        }
    }
}
