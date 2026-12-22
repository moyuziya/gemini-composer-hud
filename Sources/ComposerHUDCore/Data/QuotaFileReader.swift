import Foundation

/// Reads non-secret quota snapshots published by our official Antigravity plugin sidecar
/// (`~/.gemini/antigravity/plugin_data/gemini-composer-hud/quota.json`) and computes 7-day linear pace plans.
public final class QuotaFileReader: Sendable {
    /// Soft staleness threshold (60 min): keeps showing last synced percentages with an honest "待刷新" badge instead of abruptly mutating into raw token counts.
    public static let softStaleTTLSeconds: TimeInterval = 3600
    /// Hard expiry threshold (24 hours): after a full day without updates, fall back cleanly to local read-only token burn stats.
    public static let stalenessTTLSeconds: TimeInterval = 86_400
    public let quotaFileURL: URL

    public init(
        quotaFileURL: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/antigravity/plugin_data/gemini-composer-hud/quota.json")
    ) {
        self.quotaFileURL = quotaFileURL
    }

    private struct SidecarQuotaPayload: Decodable {
        let updatedAtMs: Double?
        let statusNote: String?
        let pools: [SidecarPool]?
    }

    private struct SidecarPool: Decodable {
        let id: String
        let displayName: String
        let fiveHourRemainingFraction: Double?
        let fiveHourResetISO: String?
        let weeklyRemainingFraction: Double?
        let weeklyResetISO: String?
    }

    public func loadQuota(
        localFiveHourTokens: Int,
        localWeeklyTokens: Int,
        now: Date = Date()
    ) -> QuotaSnapshot {
        guard let data = try? Data(contentsOf: quotaFileURL),
              let payload = try? JSONDecoder().decode(SidecarQuotaPayload.self, from: data),
              let rawPools = payload.pools,
              !rawPools.isEmpty else {
            return QuotaSnapshot(
                source: .localBurnFallback,
                updatedAt: nil,
                pools: [],
                localFiveHourTokens: localFiveHourTokens,
                localWeeklyTokens: localWeeklyTokens,
                statusNote: "官方额度插件尚未连上（重启 Gemini.app 后自动接入 5h / 周实时额度）"
            )
        }

        let updatedAt = payload.updatedAtMs.flatMap { $0.isFinite ? Date(timeIntervalSince1970: $0 / 1000.0) : nil }

        // Hard expiry after 24 hours: avoid showing day-old numbers from a previous day
        if let updatedAt, now.timeIntervalSince(updatedAt) > Self.stalenessTTLSeconds {
            return QuotaSnapshot(
                source: .localBurnFallback,
                updatedAt: updatedAt,
                pools: [],
                localFiveHourTokens: localFiveHourTokens,
                localWeeklyTokens: localWeeklyTokens,
                statusNote: "额度快照已超过 24 小时未更新，使用 /composer-hud 即可立即刷新",
                isStale: true,
                hasResetElapsed: true
            )
        }

        let pools: [QuotaPoolSnapshot] = rawPools.compactMap { raw in
            let safe5h = raw.fiveHourRemainingFraction.flatMap { $0.isFinite ? max(0, min(1, $0)) : nil }
            let safeWeek = raw.weeklyRemainingFraction.flatMap { $0.isFinite ? max(0, min(1, $0)) : nil }
            guard safe5h != nil || safeWeek != nil else { return nil }
            let fiveH = safe5h.map { Int(($0 * 100).rounded()) }
            let weekly = safeWeek.map { Int(($0 * 100).rounded()) }
            let fiveReset = parseISO(raw.fiveHourResetISO)
            let weekReset = parseISO(raw.weeklyResetISO)
            let pace = Self.computeWeeklyPace(
                weeklyRemainingFraction: safeWeek,
                weeklyResetDate: weekReset,
                now: now
            )
            return QuotaPoolSnapshot(
                id: raw.id,
                displayName: raw.displayName,
                fiveHourRemainingPct: fiveH,
                fiveHourResetDate: fiveReset,
                weeklyRemainingPct: weekly,
                weeklyResetDate: weekReset,
                pacePlan: pace
            )
        }

        guard !pools.isEmpty else {
            return QuotaSnapshot(
                source: .localBurnFallback,
                updatedAt: updatedAt,
                pools: [],
                localFiveHourTokens: localFiveHourTokens,
                localWeeklyTokens: localWeeklyTokens,
                statusNote: payload.statusNote ?? "当前未返回有效额度数据，已切换本地统计"
            )
        }

        let resetElapsed = pools.contains { pool in
            if let fReset = pool.fiveHourResetDate, fReset <= now { return true }
            if let wReset = pool.weeklyResetDate, wReset <= now { return true }
            return false
        }
        let ageStale = updatedAt.map { now.timeIntervalSince($0) > Self.softStaleTTLSeconds } ?? false
        let isStale = resetElapsed || ageStale

        let resolvedNote: String = {
            if resetElapsed {
                return "额度窗口已过重置时间，待刷新"
            }
            if ageStale {
                return "距上次同步已超过 1 小时，待刷新"
            }
            return payload.statusNote ?? "已接入官方额度通道"
        }()

        return QuotaSnapshot(
            source: .officialSidecar,
            updatedAt: updatedAt,
            pools: pools,
            localFiveHourTokens: localFiveHourTokens,
            localWeeklyTokens: localWeeklyTokens,
            statusNote: resolvedNote,
            isStale: isStale,
            hasResetElapsed: resetElapsed
        )
    }

    public static func computeWeeklyPace(
        weeklyRemainingFraction: Double?,
        weeklyResetDate: Date?,
        now: Date = Date()
    ) -> WeeklyPacePlan? {
        guard let rem = weeklyRemainingFraction, rem.isFinite, let reset = weeklyResetDate else { return nil }
        let clampedRem = max(0.0, min(1.0, rem))
        let weekSeconds: Double = 7 * 86400
        let remainingSec = max(0.0, min(weekSeconds, reset.timeIntervalSince(now)))
        let elapsedSec = max(0.0, weekSeconds - remainingSec)
        let elapsedDays = elapsedSec / 86400.0
        let remainingDays = max(0.05, remainingSec / 86400.0)

        let dayIndex = min(7, max(1, Int(floor(elapsedDays)) + 1))
        let expectedRemainingFraction = max(0.0, min(1.0, remainingSec / weekSeconds))

        let actualUsed = 1.0 - clampedRem
        let expectedUsed = 1.0 - expectedRemainingFraction
        let aheadPct = Int(((actualUsed - expectedUsed) * 100.0).rounded())
        let dailyAllowancePct = Int(((clampedRem * 100.0) / max(1.0, ceil(remainingDays))).rounded())

        let runwayDays: Double? = {
            guard actualUsed >= 0.015, elapsedDays >= 0.08 else { return nil }
            let burnPerDay = actualUsed / elapsedDays
            guard burnPerDay > 0.0001 else { return nil }
            let raw = clampedRem / burnPerDay
            return min(99.9, (raw * 10).rounded() / 10)
        }()

        return WeeklyPacePlan(
            dayIndex: dayIndex,
            totalDays: 7,
            expectedRemainingFraction: expectedRemainingFraction,
            aheadOfPacePct: aheadPct,
            dailyAllowancePct: dailyAllowancePct,
            estimatedRunwayDays: runwayDays
        )
    }

    private func parseISO(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        let withFrac = ISO8601DateFormatter()
        withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFrac.date(from: raw) { return d }
        let basic = ISO8601DateFormatter()
        basic.formatOptions = [.withInternetDateTime]
        return basic.date(from: raw)
    }
}
