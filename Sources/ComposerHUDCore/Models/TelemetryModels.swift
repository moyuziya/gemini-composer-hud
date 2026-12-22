import Foundation

// MARK: - Context Window Popover Models

public struct ContextCategoryChild: Equatable, Sendable, Identifiable {
    public let id: String
    public let label: String
    public let tokens: Int
    public let percent: Double

    public init(id: String, label: String, tokens: Int, percent: Double) {
        self.id = id
        self.label = label
        self.tokens = tokens
        self.percent = percent
    }
}

public struct ContextCategoryItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let label: String
    public let tokens: Int
    public let percent: Double
    public let colorHex: UInt32
    public let isFreeSpace: Bool
    public let children: [ContextCategoryChild]

    public init(
        id: String,
        label: String,
        tokens: Int,
        percent: Double,
        colorHex: UInt32,
        isFreeSpace: Bool = false,
        children: [ContextCategoryChild] = []
    ) {
        self.id = id
        self.label = label
        self.tokens = tokens
        self.percent = percent
        self.colorHex = colorHex
        self.isFreeSpace = isFreeSpace
        self.children = children
    }
}

public struct ContextWindowSnapshot: Equatable, Sendable {
    public let usedTokens: Int
    public let maxTokens: Int
    public let usedPercent: Double
    public let cachedTokens: Int
    public let newInputTokens: Int
    public let cacheReusePercent: Double
    public let newInputPercent: Double
    public let categories: [ContextCategoryItem]
    public let isEstimated: Bool

    public init(
        usedTokens: Int,
        maxTokens: Int,
        usedPercent: Double,
        cachedTokens: Int,
        newInputTokens: Int,
        cacheReusePercent: Double,
        newInputPercent: Double,
        categories: [ContextCategoryItem],
        isEstimated: Bool = false
    ) {
        self.usedTokens = usedTokens
        self.maxTokens = maxTokens
        self.usedPercent = usedPercent
        self.cachedTokens = cachedTokens
        self.newInputTokens = newInputTokens
        self.cacheReusePercent = cacheReusePercent
        self.newInputPercent = newInputPercent
        self.categories = categories
        self.isEstimated = isEstimated
    }

    public static let empty = ContextWindowSnapshot(
        usedTokens: 0,
        maxTokens: 1_000_000,
        usedPercent: 0,
        cachedTokens: 0,
        newInputTokens: 0,
        cacheReusePercent: 0,
        newInputPercent: 0,
        categories: [],
        isEstimated: true
    )
}

// MARK: - Session Stats & Dual-Curve Popover Models

public struct ThroughputPoint: Equatable, Sendable, Identifiable {
    public let id: Int
    public let stepIndex: Int
    public let tps: Double
    public let cacheHitPercent: Double
    public let outputTokens: Int
    public let ttftSec: Double
    public let isStreaming: Bool

    public init(
        stepIndex: Int,
        tps: Double,
        cacheHitPercent: Double,
        outputTokens: Int,
        ttftSec: Double,
        isStreaming: Bool
    ) {
        self.id = stepIndex
        self.stepIndex = stepIndex
        self.tps = tps
        self.cacheHitPercent = cacheHitPercent
        self.outputTokens = outputTokens
        self.ttftSec = ttftSec
        self.isStreaming = isStreaming
    }
}

public struct SessionStatsSnapshot: Equatable, Sendable {
    public let conversationId: String
    public let title: String
    public let turns: Int
    public let steps: Int
    public let modelName: String
    public let totalTokens: Int
    public let totalInputTokens: Int
    public let totalCachedTokens: Int
    public let totalOutputTokens: Int
    public let totalThinkingTokens: Int
    public let estimatedCostUSD: Double
    public let avgTps: Double
    public let peakTps: Double
    public let latestTps: Double
    public let recentMeanTps: Double
    public let cacheHitPercent: Double
    public let modelTimeSec: Double
    public let toolTimeSec: Double
    public let avgTtftSec: Double
    public let latestTtftSec: Double
    public let recentPoints: [ThroughputPoint]
    public let isWorking: Bool
    public let compactionCount: Int

    public init(
        conversationId: String,
        title: String,
        turns: Int,
        steps: Int,
        modelName: String,
        totalTokens: Int,
        totalInputTokens: Int,
        totalCachedTokens: Int,
        totalOutputTokens: Int,
        totalThinkingTokens: Int,
        estimatedCostUSD: Double,
        avgTps: Double,
        peakTps: Double,
        latestTps: Double,
        recentMeanTps: Double,
        cacheHitPercent: Double,
        modelTimeSec: Double,
        toolTimeSec: Double,
        avgTtftSec: Double,
        latestTtftSec: Double,
        recentPoints: [ThroughputPoint],
        isWorking: Bool,
        compactionCount: Int
    ) {
        self.conversationId = conversationId
        self.title = title
        self.turns = turns
        self.steps = steps
        self.modelName = modelName
        self.totalTokens = totalTokens
        self.totalInputTokens = totalInputTokens
        self.totalCachedTokens = totalCachedTokens
        self.totalOutputTokens = totalOutputTokens
        self.totalThinkingTokens = totalThinkingTokens
        self.estimatedCostUSD = estimatedCostUSD
        self.avgTps = avgTps
        self.peakTps = peakTps
        self.latestTps = latestTps
        self.recentMeanTps = recentMeanTps
        self.cacheHitPercent = cacheHitPercent
        self.modelTimeSec = modelTimeSec
        self.toolTimeSec = toolTimeSec
        self.avgTtftSec = avgTtftSec
        self.latestTtftSec = latestTtftSec
        self.recentPoints = recentPoints
        self.isWorking = isWorking
        self.compactionCount = compactionCount
    }

    public static let empty = SessionStatsSnapshot(
        conversationId: "",
        title: "",
        turns: 0,
        steps: 0,
        modelName: "—",
        totalTokens: 0,
        totalInputTokens: 0,
        totalCachedTokens: 0,
        totalOutputTokens: 0,
        totalThinkingTokens: 0,
        estimatedCostUSD: 0,
        avgTps: 0,
        peakTps: 0,
        latestTps: 0,
        recentMeanTps: 0,
        cacheHitPercent: 0,
        modelTimeSec: 0,
        toolTimeSec: 0,
        avgTtftSec: 0,
        latestTtftSec: 0,
        recentPoints: [],
        isWorking: false,
        compactionCount: 0
    )
}

// MARK: - Quota Popover Models

public struct WeeklyPacePlan: Equatable, Sendable {
    /// 1...7
    public let dayIndex: Int
    public let totalDays: Int
    /// Linear reference remaining fraction (e.g., 0.85 means 15% of the week has elapsed -> 85% should remain).
    public let expectedRemainingFraction: Double
    /// Positive means burning faster than uniform pace ("超前 X%"); negative means saving ("余量 +X%").
    public let aheadOfPacePct: Int
    /// Sustainable daily % remaining for the rest of the cycle.
    public let dailyAllowancePct: Int
    /// Estimated days current remaining quota will last at current burn rate.
    public let estimatedRunwayDays: Double?

    public init(
        dayIndex: Int,
        totalDays: Int = 7,
        expectedRemainingFraction: Double,
        aheadOfPacePct: Int,
        dailyAllowancePct: Int,
        estimatedRunwayDays: Double?
    ) {
        self.dayIndex = dayIndex
        self.totalDays = totalDays
        self.expectedRemainingFraction = expectedRemainingFraction
        self.aheadOfPacePct = aheadOfPacePct
        self.dailyAllowancePct = dailyAllowancePct
        self.estimatedRunwayDays = estimatedRunwayDays
    }
}

public struct QuotaPoolSnapshot: Equatable, Sendable, Identifiable {
    public let id: String
    public let displayName: String
    public let fiveHourRemainingPct: Int?
    public let fiveHourResetDate: Date?
    public let weeklyRemainingPct: Int?
    public let weeklyResetDate: Date?
    public let pacePlan: WeeklyPacePlan?

    public init(
        id: String,
        displayName: String,
        fiveHourRemainingPct: Int?,
        fiveHourResetDate: Date?,
        weeklyRemainingPct: Int?,
        weeklyResetDate: Date?,
        pacePlan: WeeklyPacePlan?
    ) {
        self.id = id
        self.displayName = displayName
        self.fiveHourRemainingPct = fiveHourRemainingPct
        self.fiveHourResetDate = fiveHourResetDate
        self.weeklyRemainingPct = weeklyRemainingPct
        self.weeklyResetDate = weeklyResetDate
        self.pacePlan = pacePlan
    }
}

public enum QuotaSourceMode: String, Equatable, Sendable {
    case officialSidecar
    case localBurnFallback
}

public struct QuotaSnapshot: Equatable, Sendable {
    public let source: QuotaSourceMode
    public let updatedAt: Date?
    public let pools: [QuotaPoolSnapshot]
    public let localFiveHourTokens: Int
    public let localWeeklyTokens: Int
    public let statusNote: String
    public let isStale: Bool
    public let hasResetElapsed: Bool

    public init(
        source: QuotaSourceMode,
        updatedAt: Date?,
        pools: [QuotaPoolSnapshot],
        localFiveHourTokens: Int = 0,
        localWeeklyTokens: Int = 0,
        statusNote: String = "",
        isStale: Bool = false,
        hasResetElapsed: Bool = false
    ) {
        self.source = source
        self.updatedAt = updatedAt
        self.pools = pools
        self.localFiveHourTokens = localFiveHourTokens
        self.localWeeklyTokens = localWeeklyTokens
        self.statusNote = statusNote
        self.isStale = isStale
        self.hasResetElapsed = hasResetElapsed
    }

    public var primaryPool: QuotaPoolSnapshot? {
        pools.first(where: { $0.displayName.localizedCaseInsensitiveContains("gemini") }) ?? pools.first
    }

    /// Picks the quota pool matching the active composer model (Gemini vs Claude/GPT), falling back to `primaryPool`.
    public func pool(forModelName modelName: String?) -> QuotaPoolSnapshot? {
        guard !pools.isEmpty else { return nil }
        if let raw = modelName?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !raw.isEmpty {
            if raw.contains("claude") || raw.contains("gpt") || raw.contains("opus") || raw.contains("sonnet") || raw.contains("o1") || raw.contains("o3") {
                if let match = pools.first(where: {
                    let n = $0.displayName.lowercased()
                    return n.contains("claude") || n.contains("gpt") || n.contains("third") || n.contains("3p")
                }) {
                    return match
                }
            } else if raw.contains("gemini") || raw.contains("neon") || raw.contains("carbon") || raw.contains("argon") || raw.contains("hydrogen") || raw.contains("helium") || raw.contains("flash") {
                if let match = pools.first(where: { $0.displayName.localizedCaseInsensitiveContains("gemini") }) {
                    return match
                }
            }
        }
        return primaryPool
    }

    /// 0.0...1.0 fraction for the perimeter quota halo ring; nil when official quota is unavailable (renders subtle neutral rim).
    public var haloFraction: Double? {
        haloFraction(forModelName: nil)
    }

    public func haloFraction(forModelName modelName: String?) -> Double? {
        guard source == .officialSidecar, let p = pool(forModelName: modelName) else { return nil }
        if let f = p.fiveHourRemainingPct {
            return max(0, min(1, Double(f) / 100.0))
        }
        if let w = p.weeklyRemainingPct {
            return max(0, min(1, Double(w) / 100.0))
        }
        return nil
    }

    public static let unavailable = QuotaSnapshot(
        source: .localBurnFallback,
        updatedAt: nil,
        pools: [],
        localFiveHourTokens: 0,
        localWeeklyTokens: 0,
        statusNote: "等待官方额度插件同步（重启 Gemini.app 后自动接入实时 5h / 周额度）"
    )
}

// MARK: - Git Workspace Bar Models

public struct GitBranchItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let isCurrent: Bool
    public let worktreePath: String?

    public init(name: String, isCurrent: Bool, worktreePath: String? = nil) {
        self.id = name
        self.name = name
        self.isCurrent = isCurrent
        self.worktreePath = worktreePath
    }
}

public struct GitWorkspaceSnapshot: Equatable, Sendable {
    public let workspacePath: String
    public let projectName: String
    public let isGitRepo: Bool
    public let currentBranch: String
    public let dirtyCount: Int
    public let aheadCount: Int
    public let behindCount: Int
    public let branches: [GitBranchItem]

    public init(
        workspacePath: String,
        projectName: String,
        isGitRepo: Bool,
        currentBranch: String,
        dirtyCount: Int,
        aheadCount: Int = 0,
        behindCount: Int = 0,
        branches: [GitBranchItem] = []
    ) {
        self.workspacePath = workspacePath
        self.projectName = projectName
        self.isGitRepo = isGitRepo
        self.currentBranch = currentBranch
        self.dirtyCount = dirtyCount
        self.aheadCount = aheadCount
        self.behindCount = behindCount
        self.branches = branches
    }
}

// MARK: - Formatting Helpers

public enum HUDFormatter {
    public static func compactChineseTokens(_ count: Int) -> String {
        if count >= 100_000_000 {
            return String(format: "%.2f亿", Double(count) / 100_000_000.0)
        }
        if count >= 10_000 {
            let val = Double(count) / 10_000.0
            if val >= 100 {
                return String(format: "%.1f万", val)
            }
            return String(format: "%.2f万", val)
        }
        return "\(count)"
    }

    public static func durationZH(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        if total < 60 {
            if seconds < 10 && seconds > 0 {
                return String(format: "%.1f秒", seconds)
            }
            return "\(total)秒"
        }
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return "\(h)小时\(m)分"
        }
        return "\(m)分\(s)秒"
    }

    public static func countdownZH(until date: Date?, now: Date = Date()) -> String {
        guard let date else { return "—" }
        let sec = Int(date.timeIntervalSince(now))
        if sec <= 0 { return "即将重置" }
        let days = sec / 86400
        let hours = (sec % 86400) / 3600
        let mins = (sec % 3600) / 60
        if days > 0 {
            return "\(days)天\(hours)小时后"
        }
        if hours > 0 {
            return "\(hours)小时\(mins)分后"
        }
        return "\(max(1, mins))分钟后"
    }

    public static func formatCost(usd: Double, inCNY: Bool, rate: Double) -> String {
        if inCNY {
            return String(format: "¥%.2f", usd * rate)
        }
        return String(format: "$%.2f", usd)
    }

    public static func formatPercent(_ pct: Double) -> String {
        String(format: "%.1f%%", max(0, min(100, pct)))
    }
}
