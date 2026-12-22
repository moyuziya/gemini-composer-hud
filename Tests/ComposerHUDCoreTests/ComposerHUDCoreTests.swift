import ComposerHUDCore
import CoreGraphics
import Foundation
import Testing

@Suite("ComposerHUDCore Tests")
struct ComposerHUDCoreTests {

    @Test("Season resolves accurately across all 12 months")
    func testSeasonCalendarResolution() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!

        func makeDate(month: Int, hour: Int) -> Date {
            cal.date(from: DateComponents(year: 2026, month: month, day: 15, hour: hour, minute: 0))!
        }

        #expect(Season.from(date: makeDate(month: 3, hour: 12), calendar: cal) == .spring)
        #expect(Season.from(date: makeDate(month: 5, hour: 12), calendar: cal) == .spring)
        #expect(Season.from(date: makeDate(month: 6, hour: 12), calendar: cal) == .summer)
        #expect(Season.from(date: makeDate(month: 8, hour: 12), calendar: cal) == .summer)
        #expect(Season.from(date: makeDate(month: 9, hour: 12), calendar: cal) == .autumn)
        #expect(Season.from(date: makeDate(month: 11, hour: 12), calendar: cal) == .autumn)
        #expect(Season.from(date: makeDate(month: 12, hour: 12), calendar: cal) == .winter)
        #expect(Season.from(date: makeDate(month: 2, hour: 12), calendar: cal) == .winter)
    }

    @Test("Daypart resolves accurately across Dawn, Daylight, Dusk, Night boundaries")
    func testDaypartResolution() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!

        func makeHour(_ hour: Int) -> Date {
            cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: hour, minute: 30))!
        }

        #expect(Daypart.from(date: makeHour(5), calendar: cal) == .dawn)
        #expect(Daypart.from(date: makeHour(8), calendar: cal) == .dawn)
        #expect(Daypart.from(date: makeHour(9), calendar: cal) == .daylight)
        #expect(Daypart.from(date: makeHour(16), calendar: cal) == .daylight)
        #expect(Daypart.from(date: makeHour(17), calendar: cal) == .dusk)
        #expect(Daypart.from(date: makeHour(19), calendar: cal) == .dusk)
        #expect(Daypart.from(date: makeHour(20), calendar: cal) == .night)
        #expect(Daypart.from(date: makeHour(3), calendar: cal) == .night)
    }

    @Test("All 16 Season × Daypart palettes are distinct and well-formed")
    func testAllSixteenPalettes() {
        var titles = Set<String>()
        for season in Season.allCases {
            for dp in Daypart.allCases {
                let p = SeasonalAtmospherePalette.resolve(season: season, daypart: dp)
                #expect(p.season == season)
                #expect(p.daypart == dp)
                #expect(!p.title.isEmpty)
                #expect(p.workingBeamColors.count >= 3)
                titles.insert(p.title)
            }
        }
        #expect(titles.count == 16)
    }

    @Test("Protobuf wire decoder parses varint, string, and nested submessages cleanly")
    func testProtobufWireDecoder() {
        // Construct wire bytes: field 1 varint = 150, field 2 string = "hello"
        let bytes: [UInt8] = [
            0x08, 0x96, 0x01,                           // field 1, varint 150
            0x12, 0x05, 0x68, 0x65, 0x6C, 0x6C, 0x6F    // field 2, string "hello"
        ]
        let msg = ProtobufWireDecoder.decode(Data(bytes))
        #expect(msg.getVarint(1) == 150)
        #expect(msg.getString(2) == "hello")
    }

    @Test("Largest-remainder apportion preserves exact target sum")
    func testApportionExactSum() {
        let weights = [459_800, 3_855, 9_824, 5_027, 2_903, 1_634]
        let target = 500_000
        let out = ConversationTelemetryReader.apportion(weights: weights, targetTotal: target)
        #expect(out.reduce(0, +) == target)
        #expect(out[0] > out[2])
    }

    @Test("Weekly pace math matches 7-day uniform reference tick and runway")
    func testWeeklyPaceMath() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        // 6 days 6 hours remaining => 18 hours elapsed (Day 1/7), expected remaining ~ 89.3%
        let reset = now.addingTimeInterval(6 * 86400 + 6 * 3600)
        let pace = QuotaFileReader.computeWeeklyPace(
            weeklyRemainingFraction: 0.74,
            weeklyResetDate: reset,
            now: now
        )
        #expect(pace != nil)
        #expect(pace?.dayIndex == 1)
        #expect((pace?.aheadOfPacePct ?? 0) >= 14 && (pace?.aheadOfPacePct ?? 0) <= 16)
        #expect((pace?.estimatedRunwayDays ?? 0) > 1.8 && (pace?.estimatedRunwayDays ?? 0) < 2.6)
    }

    @Test("Composer layout places 3 pills inline in wide gap and elevates in narrow gap")
    func testComposerLayoutFallback() {
        let wideGeom = GeminiComposerGeometry(
            hostWindowID: 1,
            hostWindowFrameQuartz: CGRect(x: 0, y: 0, width: 1900, height: 1100),
            composerInnerFrameQuartz: CGRect(x: 701, y: 1053, width: 759, height: 70),
            modelButtonFrameQuartz: CGRect(x: 731, y: 1095, width: 135, height: 28),
            permissionsButtonFrameQuartz: CGRect(x: 1274, y: 1095, width: 80, height: 28),
            activeConversationId: "abc-123",
            isHostFrontmost: true,
            isHostVisible: true,
            hasCancelButtonVisible: false,
            isDarkAppearance: false
        )
        let wideLayout = ComposerLayoutPlanner.plan(geometry: wideGeom, showGitBar: true)
        #expect(wideLayout != nil)
        #expect(wideLayout?.placementMode == .inlineFull)
        #expect(wideLayout?.gitBarRect != nil)

        let narrowGeom = GeminiComposerGeometry(
            hostWindowID: 1,
            hostWindowFrameQuartz: CGRect(x: 0, y: 0, width: 520, height: 900),
            composerInnerFrameQuartz: CGRect(x: 40, y: 780, width: 340, height: 70),
            modelButtonFrameQuartz: CGRect(x: 60, y: 822, width: 140, height: 28),
            permissionsButtonFrameQuartz: CGRect(x: 280, y: 822, width: 80, height: 28),
            activeConversationId: "abc-123",
            isHostFrontmost: true,
            isHostVisible: true,
            hasCancelButtonVisible: false,
            isDarkAppearance: false
        )
        let narrowLayout = ComposerLayoutPlanner.plan(geometry: narrowGeom, showGitBar: true)
        #expect(narrowLayout?.placementMode == .elevatedAboveComposer)
        // Verify Git bar and elevated metrics bar never overlap in narrow windows!
        if let gitR = narrowLayout?.gitBarRect, let metR = narrowLayout?.metricsBarRect {
            #expect(!gitR.intersects(metR))
        }
    }

    @Test("Protobuf decoder handles malformed Int.max length without integer overflow crash")
    func testProtobufOverflowDefense() {
        // field 1, wireType 2 (bytes), length varint = 0x7FFF_FFFF_FFFF_FFFF (9 bytes)
        let corrupt: [UInt8] = [0x0A, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x7F, 0x41]
        let msg = ProtobufWireDecoder.decode(Data(corrupt))
        #expect(msg.isEmpty)
    }

    @Test("Category localization maps Unspecified cleanly and ranks Chat Messages first")
    func testCategoryCanonicalOrdering() {
        let (msgLabel, _, msgRank) = ConversationTelemetryReader.localizeCategory("Chat Messages")
        let (unspecLabel, _, unspecRank) = ConversationTelemetryReader.localizeCategory("Unspecified")
        #expect(msgLabel == "消息")
        #expect(unspecLabel == "其他开销")
        #expect(msgRank < unspecRank)
    }

    @Test("Quota staleness preserves soft-stale percentages (1h..24h), detects elapsed reset, and falls back after 24h")
    func testQuotaStalenessFallback() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("stale-quota-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let now = Date()

        // 1) 70 minutes old -> preserves official pools & halo, marks isStale = true (never abruptly jumps to raw tokens!)
        let softOldMs = (now.timeIntervalSince1970 - 4200) * 1000.0
        let futureReset = ISO8601DateFormatter().string(from: now.addingTimeInterval(7200))
        let softJSON = """
        {"updatedAtMs": \(softOldMs), "pools": [{"id":"gemini","displayName":"Gemini Models","fiveHourRemainingFraction":0.92,"fiveHourResetISO":"\(futureReset)","weeklyRemainingFraction":0.60}]}
        """
        try softJSON.write(to: tmp, atomically: true, encoding: .utf8)
        let softSnap = QuotaFileReader(quotaFileURL: tmp).loadQuota(localFiveHourTokens: 5000, localWeeklyTokens: 12000, now: now)
        #expect(softSnap.source == .officialSidecar)
        #expect(softSnap.isStale == true)
        #expect(softSnap.hasResetElapsed == false)
        #expect(softSnap.haloFraction == 0.92)

        // 2) Past reset timestamp -> marks hasResetElapsed = true & isStale = true while preserving percentages
        let pastReset = ISO8601DateFormatter().string(from: now.addingTimeInterval(-600))
        let resetJSON = """
        {"updatedAtMs": \((now.timeIntervalSince1970 - 1200) * 1000.0), "pools": [{"id":"gemini","displayName":"Gemini Models","fiveHourRemainingFraction":0.88,"fiveHourResetISO":"\(pastReset)"}]}
        """
        try resetJSON.write(to: tmp, atomically: true, encoding: .utf8)
        let resetSnap = QuotaFileReader(quotaFileURL: tmp).loadQuota(localFiveHourTokens: 5000, localWeeklyTokens: 12000, now: now)
        #expect(resetSnap.source == .officialSidecar)
        #expect(resetSnap.isStale == true)
        #expect(resetSnap.hasResetElapsed == true)

        // 3) Over 24 hours old -> honestly falls back to local burn stats
        let hardOldMs = (now.timeIntervalSince1970 - 90_000) * 1000.0
        let hardJSON = """
        {"updatedAtMs": \(hardOldMs), "pools": [{"id":"gemini","displayName":"Gemini Models","fiveHourRemainingFraction":0.95}]}
        """
        try hardJSON.write(to: tmp, atomically: true, encoding: .utf8)
        let hardSnap = QuotaFileReader(quotaFileURL: tmp).loadQuota(localFiveHourTokens: 5000, localWeeklyTokens: 12000, now: now)
        #expect(hardSnap.source == .localBurnFallback)
        #expect(hardSnap.haloFraction == nil)
    }

    @Test("Sidebar-narrowed composer elevates cleanly instead of hiding context % and matches model quota pool")
    func testSidebarNarrowLayoutAndModelPoolMatch() throws {
        // Real 554px composer geometry when a side pane opens (middle gap ~ 195pt)
        let sidebarGeom = GeminiComposerGeometry(
            hostWindowID: 1,
            hostWindowFrameQuartz: CGRect(x: 0, y: 0, width: 1512, height: 982),
            composerInnerFrameQuartz: CGRect(x: 240, y: 860, width: 554, height: 70),
            modelButtonFrameQuartz: CGRect(x: 270, y: 902, width: 185, height: 28),
            permissionsButtonFrameQuartz: CGRect(x: 668, y: 902, width: 82, height: 28),
            activeConversationId: "abc-123",
            activeModelName: "Select model, current: Gemini 4 Neon Extra High",
            isHostFrontmost: true,
            isHostVisible: true,
            hasCancelButtonVisible: false,
            isDarkAppearance: false
        )
        let layout = ComposerLayoutPlanner.plan(geometry: sidebarGeom, showGitBar: true)
        #expect(layout != nil)
        #expect(layout?.placementMode == .elevatedAboveComposer)
        if let g = layout?.gitBarRect, let m = layout?.metricsBarRect {
            #expect(!g.intersects(m))
        }

        // Fresh multi-pool quota snapshot matching Gemini vs Claude/GPT models
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("fresh-quota-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let nowMs = Date().timeIntervalSince1970 * 1000.0
        let json = """
        {
          "updatedAtMs": \(nowMs),
          "statusNote": "实时同步中",
          "pools": [
            {"id":"pool-0-gemini","displayName":"Gemini Models","fiveHourRemainingFraction":0.90,"weeklyRemainingFraction":0.61},
            {"id":"pool-1-claude","displayName":"Claude and GPT models","fiveHourRemainingFraction":1.0,"weeklyRemainingFraction":1.0}
          ]
        }
        """
        try json.write(to: tmp, atomically: true, encoding: .utf8)
        let snap = QuotaFileReader(quotaFileURL: tmp).loadQuota(localFiveHourTokens: 1000, localWeeklyTokens: 5000)
        #expect(snap.source == .officialSidecar)
        #expect(snap.pool(forModelName: "Gemini 4 Neon Extra High")?.fiveHourRemainingPct == 90)
        #expect(snap.pool(forModelName: "Gemini 4 Neon Extra High")?.weeklyRemainingPct == 61)
        #expect(snap.pool(forModelName: "Claude Opus 5.5")?.fiveHourRemainingPct == 100)
        #expect(snap.haloFraction(forModelName: "Gemini 4 Neon") == 0.90)
        #expect(snap.haloFraction(forModelName: "Claude Opus 5.5") == 1.0)
    }

    @Test("SemVer comparison and allowlisted GitHub release URL guard")
    func testSemVerAndReleaseURLSafety() {
        #expect(SemVer(parsing: "v1.0.1")! > SemVer(parsing: "1.0.0")!)
        #expect(SemVer(parsing: "1.2.0")! > SemVer(parsing: "1.1.9")!)
        #expect(SemVer(parsing: "v2.0.0-beta.1")! > SemVer(parsing: "1.9.9")!)

        let okURL = URL(string: "https://github.com/moyuziya/gemini-composer-hud/releases/tag/v1.0.1")!
        let badHost = URL(string: "https://evil.example.com/moyuziya/gemini-composer-hud/releases")!
        let badRepo = URL(string: "https://github.com/other/repo/releases")!
        #expect(ReleaseUpdateChecker.isAllowedReleaseURL(okURL))
        #expect(!ReleaseUpdateChecker.isAllowedReleaseURL(badHost))
        #expect(!ReleaseUpdateChecker.isAllowedReleaseURL(badRepo))
    }

    @Test("Native Gemini Chat mode produces zero overlay hotzones and suppresses Git bar")
    func testNativeGeminiChatModeLayout() {
        let geom = GeminiComposerGeometry(
            hostMode: .geminiChat,
            hostWindowID: 2,
            hostWindowFrameQuartz: CGRect(x: 0, y: 0, width: 1400, height: 900),
            composerInnerFrameQuartz: CGRect(x: 340, y: 780, width: 720, height: 68),
            modelButtonFrameQuartz: nil,
            permissionsButtonFrameQuartz: nil,
            activeConversationId: nil,
            isHostFrontmost: true,
            isHostVisible: true,
            hasCancelButtonVisible: false,
            isDarkAppearance: false
        )
        let layout = ComposerLayoutPlanner.plan(geometry: geom, showGitBar: true)
        #expect(layout != nil)
        #expect(layout?.gitBarRect == nil)
        #expect(layout?.interactiveRects.isEmpty == true)
    }

    @Test("HostAppearanceReader parses Gemini/Antigravity themeMode accurately and HUDPreferences stays backward-compatible")
    func testHostAppearanceReaderAndPrefsMigration() throws {
        let lightJSON = Data(#"{"userSettings":{"themeMode":"THEME_MODE_LIGHT"}}"#.utf8)
        let darkJSON = Data(#"{"userSettings":{"themeMode":"THEME_MODE_DARK"}}"#.utf8)
        let sysJSON = Data(#"{"userSettings":{"themeMode":"THEME_MODE_SYSTEM"}}"#.utf8)
        let emptyJSON = Data(#"{}"#.utf8)

        #expect(HostAppearanceReader.parseThemeIsDark(from: lightJSON) == false)
        #expect(HostAppearanceReader.parseThemeIsDark(from: darkJSON) == true)
        #expect(HostAppearanceReader.parseThemeIsDark(from: sysJSON) == nil)
        #expect(HostAppearanceReader.parseThemeIsDark(from: emptyJSON) == nil)

        // Legacy v1.0.3 preferences JSON without `surfaceAppearance` must decode cleanly to `.auto`
        let legacyPrefsJSON = Data(#"{"enabled":true,"showSeasonalAtmosphere":true,"animateParticles":true,"atmosphereIntensity":"balanced","showQuotaHalo":true,"showWorkingBeam":true,"showGitBar":true,"seasonOverride":"auto","daypartOverride":"auto","language":"auto","currencyIsCNY":true,"usdToCnyRate":7.25,"dismissedUpdateVersion":""}"#.utf8)
        let decoded = try JSONDecoder().decode(HUDPreferences.self, from: legacyPrefsJSON)
        #expect(decoded.surfaceAppearance == .auto)
    }
}
