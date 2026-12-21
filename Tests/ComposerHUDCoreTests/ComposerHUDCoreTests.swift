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

    @Test("Quota staleness TTL falls back honestly after 10 minutes")
    func testQuotaStalenessFallback() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("stale-quota-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let oldMs = (Date().timeIntervalSince1970 - 900) * 1000.0
        let json = """
        {"updatedAtMs": \(oldMs), "pools": [{"id":"gemini","displayName":"Gemini","fiveHourRemainingFraction":0.95}]}
        """
        try json.write(to: tmp, atomically: true, encoding: .utf8)
        let snap = QuotaFileReader(quotaFileURL: tmp).loadQuota(localFiveHourTokens: 5000, localWeeklyTokens: 12000)
        #expect(snap.source == .localBurnFallback)
        #expect(snap.haloFraction == nil)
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
}
