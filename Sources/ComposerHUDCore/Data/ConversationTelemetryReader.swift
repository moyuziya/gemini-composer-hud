import Foundation
import os
import SQLite3

/// Full telemetry bundle produced from local read-only Antigravity SQLite databases.
public struct ConversationTelemetryBundle: Equatable, Sendable {
    public let conversationId: String
    public let title: String
    public let workspacePath: String?
    public let context: ContextWindowSnapshot
    public let stats: SessionStatsSnapshot

    public init(
        conversationId: String,
        title: String,
        workspacePath: String?,
        context: ContextWindowSnapshot,
        stats: SessionStatsSnapshot
    ) {
        self.conversationId = conversationId
        self.title = title
        self.workspacePath = workspacePath
        self.context = context
        self.stats = stats
    }
}

/// Strictly read-only SQLite telemetry reader for `~/.gemini/antigravity/conversations/*.db` and `conversation_summaries.db`.
/// Handles live WAL databases, cleanly-closed WAL databases (`immutable=1` fallback), `-wal` mtime/size change caching,
/// canonical category ordering, per-generation weighted cost & speed, and timestamp-accurate rolling burn windows.
public final class ConversationTelemetryReader: Sendable {
    public let antigravityDir: URL

    private struct FileStamp: Equatable, Sendable {
        let dbMtime: TimeInterval
        let dbSize: Int64
        let walMtime: TimeInterval
        let walSize: Int64
    }

    private struct CacheState: Sendable {
        var cachedConversationId: String = ""
        var cachedStamp: FileStamp?
        var cachedSummaryStamp: FileStamp?
        var cachedBundle: ConversationTelemetryBundle?
    }

    private let cacheLock = OSAllocatedUnfairLock(initialState: CacheState())

    public init(
        antigravityDir: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/antigravity")
    ) {
        self.antigravityDir = antigravityDir
    }

    private static let knownModelEnums: [Int: String] = [
        342: "GPT-OSS 120B (Medium)",
        1016: "Gemini 3.1 Pro (High)",
        1026: "Claude Opus 4.6 (Thinking)",
        1035: "Claude Sonnet 4.6 (Thinking)",
        1071: "Gemini 3.6 Flash (High)",
        1132: "Gemini 3.5 Flash (High)",
        1298: "Gemini 3.7 Flash",
        1318: "Gemini 3.8 Flash (High)",
        1319: "Gemini 3.8 Flash (Medium)",
        1320: "Gemini 3.8 Flash",
        1401: "Claude Opus 5.5 (Medium)",
        1402: "Claude Opus 5.5 (High)",
        1417: "Gemini Argon (High)",
        1418: "Gemini Argon (Medium)",
        1419: "Gemini Argon (Low)",
        1427: "Gemini Carbon (High)",
        1437: "Gemini Carbon (Medium)",
        1525: "Gemini Hydrogen (High)",
        1526: "Gemini Hydrogen (Medium)",
        1527: "Gemini Hydrogen (Low)",
        1528: "Gemini Hydrogen (XHigh)",
        1530: "Gemini Hydrogen (High)",
        1531: "Gemini Hydrogen (XHigh)",
        1532: "Gemini Neon (High)",
        1533: "Gemini Neon (Medium)",
        1535: "Gemini Neon (XHigh)",
        1537: "Orchestrator (Neon)",
        1667: "Orchestrator (Carbon)",
        1668: "Orchestrator (Argon)",
        1669: "Gemini Hydrogen (Orchestrator)"
    ]

    public static func isValidConversationId(_ id: String) -> Bool {
        guard !id.isEmpty, id.count <= 128 else { return false }
        return id.unicodeScalars.allSatisfy {
            CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_"
        }
    }

    /// Resolves the most recently modified conversation ID, checking BOTH `.db` and `.db-wal` timestamps.
    public func resolveLatestConversationId() -> String? {
        let dir = antigravityDir.appendingPathComponent("conversations")
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        var bestId: String?
        var bestMtime: TimeInterval = 0
        for url in urls where url.pathExtension == "db" {
            let stamp = fileStamp(forDBPath: url.path)
            let effectiveMtime = max(stamp.dbMtime, stamp.walMtime)
            if effectiveMtime > bestMtime {
                bestMtime = effectiveMtime
                bestId = url.deletingPathExtension().lastPathComponent
            }
        }
        return bestId
    }

    public func loadTelemetry(conversationId: String) -> ConversationTelemetryBundle? {
        guard Self.isValidConversationId(conversationId) else { return nil }
        let dbURL = antigravityDir
            .appendingPathComponent("conversations")
            .appendingPathComponent("\(conversationId).db")
        guard FileManager.default.fileExists(atPath: dbURL.path) else { return nil }

        let currentStamp = fileStamp(forDBPath: dbURL.path)
        let summaryURL = antigravityDir.appendingPathComponent("conversation_summaries.db")
        let summaryStamp = fileStamp(forDBPath: summaryURL.path)

        // Return cached bundle immediately if neither DB/WAL nor summary DB changed!
        if let hit = cacheLock.withLock({ state -> ConversationTelemetryBundle? in
            if state.cachedConversationId == conversationId,
               state.cachedStamp == currentStamp,
               state.cachedSummaryStamp == summaryStamp {
                return state.cachedBundle
            }
            return nil
        }) {
            return hit
        }

        let summaryInfo = readSummaryInfo(conversationId: conversationId)

        guard let validDb = openReadOnlySQLite(path: dbURL.path, busyTimeoutMs: 2500) else {
            return nil
        }
        defer { sqlite3_close(validDb) }

        let generations = readGenerations(db: validDb)
        let stepSummary = readStepSummary(db: validDb)

        let contextSnapshot = buildContextSnapshot(
            generations: generations,
            fallbackInputTokens: stepSummary.latestInputTokens,
            fallbackCachedTokens: stepSummary.latestCachedTokens,
            modelName: generations.last(where: { !$0.modelName.isEmpty })?.modelName ?? stepSummary.latestModelName
        )

        let statsSnapshot = buildSessionStats(
            conversationId: conversationId,
            title: summaryInfo.title,
            generations: generations,
            stepSummary: stepSummary,
            summaryStatus: summaryInfo.status,
            summaryNotFullyIdle: summaryInfo.notFullyIdle
        )

        let bundle = ConversationTelemetryBundle(
            conversationId: conversationId,
            title: summaryInfo.title,
            workspacePath: summaryInfo.workspacePath,
            context: contextSnapshot,
            stats: statsSnapshot
        )

        cacheLock.withLock { state in
            state.cachedConversationId = conversationId
            state.cachedStamp = currentStamp
            state.cachedSummaryStamp = summaryStamp
            state.cachedBundle = bundle
        }

        return bundle
    }

    /// Reads local rolling 5h & 7d token totals filtered by per-step timestamps (NOT whole-conversation lifetime).
    public func readLocalRollingBurn(now: Date = Date()) -> (fiveHourTokens: Int, weeklyTokens: Int) {
        let dir = antigravityDir.appendingPathComponent("conversations")
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return (0, 0) }

        let nowSec = now.timeIntervalSince1970
        let fiveHourCutoff = nowSec - 5 * 3600
        let sevenDayCutoff = nowSec - 7 * 86400

        let recentDbs = urls
            .filter { $0.pathExtension == "db" }
            .compactMap { url -> (URL, TimeInterval)? in
                let st = fileStamp(forDBPath: url.path)
                let latest = max(st.dbMtime, st.walMtime)
                guard latest >= sevenDayCutoff else { return nil }
                return (url, latest)
            }
            .sorted { $0.1 > $1.1 }
            .prefix(24)

        var fiveHour = 0
        var weekly = 0

        for (url, _) in recentDbs {
            guard let validDb = openReadOnlySQLite(path: url.path, busyTimeoutMs: 800) else { continue }
            defer { sqlite3_close(validDb) }
            let (f, w) = sumStepTokensByWindow(db: validDb, fiveHourCutoff: fiveHourCutoff, sevenDayCutoff: sevenDayCutoff)
            fiveHour += f
            weekly += w
        }
        return (fiveHour, weekly)
    }

    // MARK: - WAL-Safe Read-Only SQLite Opener

    /// Opens an Antigravity WAL SQLite database strictly read-only.
    /// Live DBs with `-wal`/`-shm` open cleanly with `SQLITE_OPEN_READONLY`.
    /// Cleanly closed WAL DBs without `-shm` fail with `SQLITE_CANTOPEN` under plain `READONLY`;
    /// retrying with `?mode=ro&immutable=1` succeeds cleanly without creating `-shm` files or modifying disk!
    private func openReadOnlySQLite(path: String, busyTimeoutMs: Int32) -> OpaquePointer? {
        var db: OpaquePointer?
        let walPath = path + "-wal"
        let hasLiveWal = FileManager.default.fileExists(atPath: walPath)

        if hasLiveWal {
            let rc = sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil)
            if rc == SQLITE_OK, let validDb = db {
                sqlite3_busy_timeout(validDb, busyTimeoutMs)
                return validDb
            }
            if let opened = db { sqlite3_close(opened); db = nil }
        } else {
            let rc = sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil)
            if rc == SQLITE_OK, let validDb = db {
                sqlite3_busy_timeout(validDb, busyTimeoutMs)
                var stmt: OpaquePointer?
                if sqlite3_prepare_v2(validDb, "SELECT 1 FROM sqlite_master LIMIT 1", -1, &stmt, nil) == SQLITE_OK {
                    sqlite3_finalize(stmt)
                    return validDb
                }
                sqlite3_finalize(stmt)
                sqlite3_close(validDb)
                db = nil
            } else if let opened = db {
                sqlite3_close(opened)
                db = nil
            }
        }

        // URI immutable read-only fallback for cleanly-closed WAL databases
        let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        let uri = "file:\(encoded)?mode=ro&immutable=1"
        let uriRc = sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX, nil)
        if uriRc == SQLITE_OK, let validDb = db {
            sqlite3_busy_timeout(validDb, busyTimeoutMs)
            return validDb
        }
        if let db { sqlite3_close(db) }
        return nil
    }

    private func fileStamp(forDBPath path: String) -> FileStamp {
        let fm = FileManager.default
        let dbAttr = try? fm.attributesOfItem(atPath: path)
        let walAttr = try? fm.attributesOfItem(atPath: path + "-wal")
        return FileStamp(
            dbMtime: (dbAttr?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0,
            dbSize: (dbAttr?[.size] as? NSNumber)?.int64Value ?? 0,
            walMtime: (walAttr?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0,
            walSize: (walAttr?[.size] as? NSNumber)?.int64Value ?? 0
        )
    }

    // MARK: - Private Summary Reader

    private struct SummaryMeta {
        let title: String
        let workspacePath: String?
        let status: String
        let notFullyIdle: Bool
    }

    private func readSummaryInfo(conversationId: String) -> SummaryMeta {
        let summaryURL = antigravityDir.appendingPathComponent("conversation_summaries.db")
        guard FileManager.default.fileExists(atPath: summaryURL.path),
              let validDb = openReadOnlySQLite(path: summaryURL.path, busyTimeoutMs: 1500) else {
            return SummaryMeta(title: "", workspacePath: nil, status: "", notFullyIdle: false)
        }
        defer { sqlite3_close(validDb) }

        let sql = "SELECT title, workspace_uris, status, not_fully_idle FROM conversation_summaries WHERE conversation_id = ? LIMIT 1"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(validDb, sql, -1, &stmt, nil) == SQLITE_OK, let validStmt = stmt else {
            return SummaryMeta(title: "", workspacePath: nil, status: "", notFullyIdle: false)
        }
        defer { sqlite3_finalize(validStmt) }

        sqlite3_bind_text(validStmt, 1, conversationId, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        guard sqlite3_step(validStmt) == SQLITE_ROW else {
            return SummaryMeta(title: "", workspacePath: nil, status: "", notFullyIdle: false)
        }

        let title = readText(validStmt, col: 0)
        let rawUris = readText(validStmt, col: 1)
        let status = readText(validStmt, col: 2)
        let notIdle = sqlite3_column_int(validStmt, 3) != 0
        let workspace = parseWorkspacePath(from: rawUris)
        return SummaryMeta(title: title, workspacePath: workspace, status: status, notFullyIdle: notIdle)
    }

    private func parseWorkspacePath(from raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("["),
           let data = trimmed.data(using: .utf8),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [String],
           let first = arr.first {
            return normalizeFileURI(first)
        }
        return normalizeFileURI(trimmed)
    }

    private func normalizeFileURI(_ raw: String) -> String? {
        let cleaned = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \"'[]"))
        guard !cleaned.isEmpty else { return nil }
        if cleaned.hasPrefix("file://"), let url = URL(string: cleaned) {
            return url.path
        }
        if cleaned.hasPrefix("/") {
            return cleaned
        }
        return nil
    }

    // MARK: - gen_metadata Decoding (Verified Antigravity 2.31.0 descriptors)

    private struct RawCategoryGroup {
        let label: String
        let tokens: Int
        let children: [(label: String, tokens: Int)]
    }

    private struct ParsedGeneration {
        let idx: Int
        let modelName: String
        let inputTokens: Int
        let cacheReadTokens: Int
        let outputTokens: Int
        let thinkingTokens: Int
        let responseTokens: Int
        let ttftSec: Double
        let streamingSec: Double
        let reportedUsedTokens: Int
        let reportedMaxTokens: Int
        let rawCategories: [RawCategoryGroup]
    }

    private func readGenerations(db: OpaquePointer) -> [ParsedGeneration] {
        let sql = "SELECT idx, data FROM gen_metadata ORDER BY idx ASC"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let validStmt = stmt else {
            return []
        }
        defer { sqlite3_finalize(validStmt) }

        var results: [ParsedGeneration] = []
        while sqlite3_step(validStmt) == SQLITE_ROW {
            let idx = Int(sqlite3_column_int64(validStmt, 0))
            guard let data = readBlob(validStmt, col: 1), !data.isEmpty else { continue }
            if let gen = decodeGeneration(idx: idx, data: data) {
                results.append(gen)
            }
        }
        return results
    }

    private func decodeGeneration(idx: Int, data: Data) -> ParsedGeneration? {
        let root = ProtobufWireDecoder.decode(data)
        guard let chat = root.getSubmessage(1) else { return nil }
        let usage = chat.getSubmessage(4)
        let modelEnum = chat.getNonNegativeInt(3)

        let rawModel = [chat.getString(19), chat.getString(21), Self.knownModelEnums[modelEnum] ?? ""]
            .first(where: { !$0.isEmpty }) ?? ""

        let inputTokens = usage?.getNonNegativeInt(2) ?? 0
        let outputTokens = usage?.getNonNegativeInt(3) ?? 0
        let cacheReadTokens = usage?.getNonNegativeInt(5) ?? 0
        let thinkingTokens = usage?.getNonNegativeInt(9) ?? 0
        let responseTokens = usage?.getNonNegativeInt(10) ?? 0

        let ttftSec = max(0, ProtobufWireDecoder.parseSeconds(chat.getData(11)))
        let streamingSec = max(0, ProtobufWireDecoder.parseSeconds(chat.getData(12)))

        var reportedUsed = 0
        var reportedMax = 0
        var rawCats: [RawCategoryGroup] = []

        if let start = chat.getSubmessage(9),
           let ctx = start.getSubmessage(10) {
            reportedUsed = ctx.getNonNegativeInt(1)
            reportedMax = ctx.getNonNegativeInt(4)
            if let breakdown = ctx.getSubmessage(3) {
                for groupMsg in breakdown.getSubmessages(1) {
                    let label = groupMsg.getString(1)
                    let tokens = groupMsg.getNonNegativeInt(4)
                    let children = groupMsg.getSubmessages(5).compactMap { child -> (String, Int)? in
                        let cLabel = child.getString(1).trimmingCharacters(in: .whitespacesAndNewlines)
                        let cTok = child.getNonNegativeInt(3)
                        guard !cLabel.isEmpty, cTok > 0 else { return nil }
                        return (cLabel, cTok)
                    }
                    if !label.isEmpty, tokens > 0 {
                        rawCats.append(RawCategoryGroup(label: label, tokens: tokens, children: children))
                    }
                }
            }
        }

        return ParsedGeneration(
            idx: idx,
            modelName: rawModel,
            inputTokens: inputTokens,
            cacheReadTokens: cacheReadTokens,
            outputTokens: outputTokens,
            thinkingTokens: thinkingTokens,
            responseTokens: responseTokens,
            ttftSec: ttftSec,
            streamingSec: streamingSec,
            reportedUsedTokens: reportedUsed,
            reportedMaxTokens: reportedMax,
            rawCategories: rawCats
        )
    }

    // MARK: - Steps Table Summary & Rolling Window Burn

    private struct StepSummary {
        var totalSteps: Int = 0
        var userTurns: Int = 0
        var compactionCount: Int = 0
        var latestStepIsRunning: Bool = false
        var toolDurationSec: Double = 0
        var modelDurationSec: Double = 0
        var latestInputTokens: Int = 0
        var latestCachedTokens: Int = 0
        var latestModelName: String = ""
        var stepPoints: [ThroughputPoint] = []
    }

    private func readStepSummary(db: OpaquePointer) -> StepSummary {
        let sql = "SELECT idx, step_type, status, metadata FROM steps ORDER BY idx ASC"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let validStmt = stmt else {
            return StepSummary()
        }
        defer { sqlite3_finalize(validStmt) }

        var summary = StepSummary()
        var lastStatus = 0
        while sqlite3_step(validStmt) == SQLITE_ROW {
            let idx = Int(sqlite3_column_int64(validStmt, 0))
            let stepType = Int(sqlite3_column_int(validStmt, 1))
            let status = Int(sqlite3_column_int(validStmt, 2))
            summary.totalSteps += 1
            lastStatus = status

            if stepType == 1 || stepType == 14 {
                summary.userTurns += 1
            }
            if stepType == 23 || stepType == 30 || stepType == 31 {
                summary.compactionCount += 1
            }

            guard let metaBlob = readBlob(validStmt, col: 3), !metaBlob.isEmpty else { continue }
            let meta = ProtobufWireDecoder.decode(metaBlob)
            let startSec = ProtobufWireDecoder.parseSeconds(meta.getData(1))
            let firstOutSec = ProtobufWireDecoder.parseSeconds(meta.getData(6))
            let endSec = ProtobufWireDecoder.parseSeconds(meta.getData(7))
            let elapsed = (endSec > startSec && startSec > 0) ? min(1800, endSec - startSec) : 0

            if let usage = meta.getSubmessage(9) {
                summary.modelDurationSec += elapsed
                let inTok = usage.getNonNegativeInt(2)
                let outTok = usage.getNonNegativeInt(3)
                let cacheTok = usage.getNonNegativeInt(5)
                let modelId = usage.getNonNegativeInt(1) != 0 ? usage.getNonNegativeInt(1) : meta.getNonNegativeInt(11)
                if let name = Self.knownModelEnums[modelId] {
                    summary.latestModelName = name
                }
                if inTok + cacheTok > 0 {
                    summary.latestInputTokens = inTok
                    summary.latestCachedTokens = cacheTok
                }
                if outTok > 0, elapsed > 0 {
                    let ttft = firstOutSec > startSec ? (firstOutSec - startSec) : 0
                    let stream = endSec > firstOutSec ? (endSec - firstOutSec) : 0
                    let isStreaming = stream >= 0.4
                    let tps = isStreaming ? (Double(outTok) / stream) : (Double(outTok) / elapsed)
                    let totalIn = inTok + cacheTok
                    let cacheHit = totalIn > 0 ? (Double(cacheTok) * 100.0 / Double(totalIn)) : 0
                    if tps.isFinite, tps > 0, tps < 2000 {
                        summary.stepPoints.append(ThroughputPoint(
                            stepIndex: idx,
                            tps: (tps * 10).rounded() / 10,
                            cacheHitPercent: (cacheHit * 10).rounded() / 10,
                            outputTokens: outTok,
                            ttftSec: (ttft * 10).rounded() / 10,
                            isStreaming: isStreaming
                        ))
                    }
                }
            } else if elapsed > 0 && elapsed < 900 {
                summary.toolDurationSec += elapsed
            }
        }
        summary.latestStepIsRunning = (lastStatus == 1 || lastStatus == 2)
        return summary
    }

    private func sumStepTokensByWindow(
        db: OpaquePointer,
        fiveHourCutoff: TimeInterval,
        sevenDayCutoff: TimeInterval
    ) -> (Int, Int) {
        let sql = "SELECT metadata FROM steps WHERE metadata IS NOT NULL"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let validStmt = stmt else {
            return (0, 0)
        }
        defer { sqlite3_finalize(validStmt) }

        var fiveHour = 0
        var weekly = 0
        while sqlite3_step(validStmt) == SQLITE_ROW {
            guard let blob = readBlob(validStmt, col: 0), !blob.isEmpty else { continue }
            let meta = ProtobufWireDecoder.decode(blob)
            guard let usage = meta.getSubmessage(9) else { continue }
            let ts = ProtobufWireDecoder.parseSeconds(meta.getData(7)) > 0
                ? ProtobufWireDecoder.parseSeconds(meta.getData(7))
                : ProtobufWireDecoder.parseSeconds(meta.getData(1))
            guard ts >= sevenDayCutoff else { continue }
            let stepTokens = usage.getNonNegativeInt(2) + usage.getNonNegativeInt(5) + usage.getNonNegativeInt(3)
            weekly += stepTokens
            if ts >= fiveHourCutoff {
                fiveHour += stepTokens
            }
        }
        return (fiveHour, weekly)
    }

    // MARK: - Context Window Snapshot Builder (Canonical Order & "Unspecified" Mapped)

    private func buildContextSnapshot(
        generations: [ParsedGeneration],
        fallbackInputTokens: Int,
        fallbackCachedTokens: Int,
        modelName: String
    ) -> ContextWindowSnapshot {
        let latestWithUsage = generations.last(where: { ($0.inputTokens + $0.cacheReadTokens) > 0 })
        let latestWithBreakdown = generations.last(where: { $0.reportedMaxTokens > 0 || !$0.rawCategories.isEmpty })

        let actualInput = latestWithUsage?.inputTokens ?? fallbackInputTokens
        let actualCached = latestWithUsage?.cacheReadTokens ?? fallbackCachedTokens
        let usedTokens = (actualInput + actualCached) > 0
            ? (actualInput + actualCached)
            : (latestWithBreakdown?.reportedUsedTokens ?? 0)

        let maxTokens: Int = {
            if let reported = latestWithBreakdown?.reportedMaxTokens, reported > 0 {
                return reported
            }
            let lower = modelName.lowercased()
            if lower.contains("claude") { return 200_000 }
            if lower.contains("flash") { return 524_288 }
            return 786_432
        }()

        let safeMax = max(max(1, maxTokens), usedTokens)
        let usedPct = Double(usedTokens) * 100.0 / Double(safeMax)

        // Split `skills` child out of System Prompt, map localized labels (including Unspecified -> 其他开销), and merge duplicates.
        struct MergedBucket {
            let zhLabel: String
            let colorHex: UInt32
            let sortRank: Int
            var tokens: Int
            var children: [(String, Int)]
        }

        var bucketByLabel: [String: MergedBucket] = [:]

        func appendBucket(rawLabel: String, tokens: Int, children: [(String, Int)]) {
            guard tokens > 0 else { return }
            let (zh, hex, rank) = Self.localizeCategory(rawLabel)
            if var existing = bucketByLabel[zh] {
                existing.tokens += tokens
                existing.children.append(contentsOf: children)
                bucketByLabel[zh] = existing
            } else {
                bucketByLabel[zh] = MergedBucket(zhLabel: zh, colorHex: hex, sortRank: rank, tokens: tokens, children: children)
            }
        }

        for g in (latestWithBreakdown?.rawCategories ?? []) {
            if g.label.lowercased() == "system prompt" {
                let skillChildren = g.children.filter { $0.label.lowercased() == "skills" }
                let otherChildren = g.children.filter { $0.label.lowercased() != "skills" }
                let skillTok = skillChildren.reduce(0) { $0 + $1.tokens }
                if skillTok > 0 {
                    appendBucket(rawLabel: g.label, tokens: max(0, g.tokens - skillTok), children: otherChildren)
                    appendBucket(rawLabel: "Skills", tokens: skillTok, children: [])
                } else {
                    appendBucket(rawLabel: g.label, tokens: g.tokens, children: g.children)
                }
            } else {
                appendBucket(rawLabel: g.label, tokens: g.tokens, children: g.children)
            }
        }

        // Canonical order: 消息 -> 系统提示 -> 系统工具 -> 技能 -> 子智能体 -> 插件 -> 其他开销 -> MCP 工具 -> 规则
        let orderedBuckets = bucketByLabel.values.sorted { lhs, rhs in
            if lhs.sortRank != rhs.sortRank { return lhs.sortRank < rhs.sortRank }
            return lhs.tokens > rhs.tokens
        }

        let weights = orderedBuckets.map(\.tokens)
        let apportioned = Self.apportion(weights: weights, targetTotal: usedTokens)

        var categories: [ContextCategoryItem] = []
        for (idx, bucket) in orderedBuckets.enumerated() {
            let tok = apportioned.isEmpty ? bucket.tokens : apportioned[idx]
            let pct = Double(tok) * 100.0 / Double(safeMax)
            let childToks = Self.apportion(weights: bucket.children.map(\.1), targetTotal: tok)
            let children: [ContextCategoryChild] = bucket.children.enumerated().compactMap { cIdx, child in
                let ct = cIdx < childToks.count ? childToks[cIdx] : child.1
                guard ct > 0 else { return nil }
                return ContextCategoryChild(
                    id: "\(idx)-\(cIdx)-\(child.0)",
                    label: child.0,
                    tokens: ct,
                    percent: (Double(ct) * 100.0 / Double(safeMax) * 10).rounded() / 10
                )
            }.sorted { $0.tokens > $1.tokens }

            categories.append(ContextCategoryItem(
                id: "cat-\(idx)-\(bucket.zhLabel)",
                label: bucket.zhLabel,
                tokens: tok,
                percent: (pct * 10).rounded() / 10,
                colorHex: bucket.colorHex,
                isFreeSpace: false,
                children: children
            ))
        }

        if categories.isEmpty && usedTokens > 0 {
            categories.append(ContextCategoryItem(
                id: "cat-messages",
                label: "消息",
                tokens: usedTokens,
                percent: (usedPct * 10).rounded() / 10,
                colorHex: 0x3B82F6,
                isFreeSpace: false
            ))
        }

        let freeTokens = max(0, safeMax - usedTokens)
        let freePct = Double(freeTokens) * 100.0 / Double(safeMax)
        categories.append(ContextCategoryItem(
            id: "cat-free",
            label: "剩余空间",
            tokens: freeTokens,
            percent: (freePct * 10).rounded() / 10,
            colorHex: 0xE5E7EB,
            isFreeSpace: true
        ))

        let cacheTotal = actualCached + actualInput
        let cachePct = cacheTotal > 0 ? (Double(actualCached) * 100.0 / Double(cacheTotal)) : 0
        let newPct = cacheTotal > 0 ? (Double(actualInput) * 100.0 / Double(cacheTotal)) : 0

        return ContextWindowSnapshot(
            usedTokens: usedTokens,
            maxTokens: safeMax,
            usedPercent: (usedPct * 10).rounded() / 10,
            cachedTokens: actualCached,
            newInputTokens: actualInput,
            cacheReusePercent: (cachePct * 10).rounded() / 10,
            newInputPercent: (newPct * 10).rounded() / 10,
            categories: categories,
            isEstimated: latestWithBreakdown == nil
        )
    }

    public static func apportion(weights: [Int], targetTotal: Int) -> [Int] {
        let totalWeight = weights.reduce(0) { $0 + max(0, $1) }
        guard totalWeight > 0, targetTotal > 0 else { return Array(repeating: 0, count: weights.count) }
        let exact = weights.map { Double(targetTotal) * Double(max(0, $0)) / Double(totalWeight) }
        var counts = exact.map { Int(floor($0)) }
        let remainders = exact.enumerated().map { (idx: $0.offset, rem: $0.element - Double(counts[$0.offset])) }
            .sorted { $0.rem > $1.rem }
        let diff = targetTotal - counts.reduce(0, +)
        if diff > 0 {
            for i in 0 ..< diff {
                counts[remainders[i % remainders.count].idx] += 1
            }
        }
        return counts
    }

    public static func localizeCategory(_ raw: String) -> (String, UInt32, Int) {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch lower {
        case "chat messages", "messages", "conversation":
            return ("消息", 0x3B82F6, 0)
        case "system prompt", "system instructions":
            return ("系统提示", 0xF97316, 1)
        case "system tools", "builtin tools", "tools":
            return ("系统工具", 0x10B981, 2)
        case "skills":
            return ("技能", 0x8B7355, 3)
        case "subagents", "subagent":
            return ("子智能体", 0x6366F1, 4)
        case "plugins", "plugin":
            return ("插件", 0xA855F7, 5)
        case "unspecified", "other", "other overhead", "overhead":
            return ("其他开销", 0xA1A1AA, 6)
        case "mcp tools", "mcp":
            return ("MCP 工具", 0x9CA3AF, 7)
        case "rules", "user rules":
            return ("规则", 0x94A3B8, 8)
        default:
            return (raw, 0x64748B, 9)
        }
    }

    // MARK: - Session Stats Snapshot Builder

    private func buildSessionStats(
        conversationId: String,
        title: String,
        generations: [ParsedGeneration],
        stepSummary: StepSummary,
        summaryStatus: String,
        summaryNotFullyIdle: Bool
    ) -> SessionStatsSnapshot {
        var totalInput = 0
        var totalCached = 0
        var totalOutput = 0
        var totalThinking = 0
        var modelTimeSec: Double = 0
        var weightedOutTokens: Double = 0
        var weightedStreamSec: Double = 0
        var ttftSum: Double = 0
        var ttftCount = 0
        var latestTtft: Double = 0
        var totalCostUSD: Double = 0
        var points: [ThroughputPoint] = []

        for gen in generations {
            totalInput += gen.inputTokens
            totalCached += gen.cacheReadTokens
            totalOutput += gen.outputTokens
            totalThinking += gen.thinkingTokens

            totalCostUSD += estimateCostUSD(
                modelName: gen.modelName,
                inputTokens: gen.inputTokens,
                cachedTokens: gen.cacheReadTokens,
                outputTokens: gen.outputTokens
            )

            let genTime = gen.ttftSec + gen.streamingSec
            modelTimeSec += genTime
            if gen.ttftSec > 0 {
                ttftSum += gen.ttftSec
                ttftCount += 1
                latestTtft = gen.ttftSec
            }

            if gen.outputTokens > 0, (gen.streamingSec > 0.1 || genTime > 0.1) {
                let isStreaming = gen.streamingSec >= 0.45
                let denom = isStreaming ? gen.streamingSec : max(0.1, genTime)
                let tps = Double(gen.outputTokens) / denom
                let totalIn = gen.inputTokens + gen.cacheReadTokens
                let cachePct = totalIn > 0 ? (Double(gen.cacheReadTokens) * 100.0 / Double(totalIn)) : 0
                if tps.isFinite, tps > 0, tps < 2000 {
                    weightedOutTokens += Double(gen.outputTokens)
                    weightedStreamSec += denom
                    points.append(ThroughputPoint(
                        stepIndex: gen.idx,
                        tps: (tps * 10).rounded() / 10,
                        cacheHitPercent: (cachePct * 10).rounded() / 10,
                        outputTokens: gen.outputTokens,
                        ttftSec: (gen.ttftSec * 10).rounded() / 10,
                        isStreaming: isStreaming
                    ))
                }
            }
        }

        if points.isEmpty {
            points = stepSummary.stepPoints
        }
        if modelTimeSec <= 0 {
            modelTimeSec = stepSummary.modelDurationSec
        }

        let recentPoints = Array(points.suffix(14))
        let avgTps: Double = {
            if weightedStreamSec > 0.2 {
                return ((weightedOutTokens / weightedStreamSec) * 10).rounded() / 10
            }
            guard !points.isEmpty else { return 0 }
            let sum = points.reduce(0.0) { $0 + $1.tps }
            return ((sum / Double(points.count)) * 10).rounded() / 10
        }()
        let peakTps = points.map(\.tps).max() ?? 0
        let latestTps = points.last?.tps ?? 0
        let recentMeanTps: Double = {
            guard !recentPoints.isEmpty else { return 0 }
            let sum = recentPoints.reduce(0.0) { $0 + $1.tps }
            return (sum / Double(recentPoints.count)).rounded()
        }()

        let totalAllInput = totalInput + totalCached
        let cacheHitPct = totalAllInput > 0 ? ((Double(totalCached) * 100.0 / Double(totalAllInput)) * 10).rounded() / 10 : 0
        let totalTokens = totalInput + totalCached + totalOutput

        let rawModelName = generations.last(where: { !$0.modelName.isEmpty })?.modelName
            ?? (stepSummary.latestModelName.isEmpty ? "Gemini" : stepSummary.latestModelName)

        let avgTtft: Double = {
            if ttftCount > 0 { return ((ttftSum / Double(ttftCount)) * 10).rounded() / 10 }
            let stepTtfts = stepSummary.stepPoints.map(\.ttftSec).filter { $0 > 0 }
            guard !stepTtfts.isEmpty else { return latestTtft }
            return ((stepTtfts.reduce(0, +) / Double(stepTtfts.count)) * 10).rounded() / 10
        }()

        // Respect conversation_summaries.status so idle chats with historical status=2 rows never spin Working Beam forever!
        let normalizedStatus = summaryStatus.uppercased()
        let isExplicitlyIdle = normalizedStatus.contains("IDLE")
        let isExplicitlyRunning = normalizedStatus.contains("RUNNING") || normalizedStatus.contains("ACTIVE")
        let isWorking: Bool = {
            if isExplicitlyIdle { return false }
            if isExplicitlyRunning { return true }
            return stepSummary.latestStepIsRunning || summaryNotFullyIdle
        }()

        return SessionStatsSnapshot(
            conversationId: conversationId,
            title: title,
            turns: stepSummary.totalSteps == 0 ? 0 : max(1, stepSummary.userTurns),
            steps: stepSummary.totalSteps,
            modelName: rawModelName,
            totalTokens: totalTokens,
            totalInputTokens: totalInput,
            totalCachedTokens: totalCached,
            totalOutputTokens: totalOutput,
            totalThinkingTokens: totalThinking,
            estimatedCostUSD: totalCostUSD,
            avgTps: avgTps,
            peakTps: peakTps,
            latestTps: latestTps,
            recentMeanTps: recentMeanTps,
            cacheHitPercent: cacheHitPct,
            modelTimeSec: modelTimeSec,
            toolTimeSec: stepSummary.toolDurationSec,
            avgTtftSec: avgTtft,
            latestTtftSec: latestTtft,
            recentPoints: recentPoints,
            isWorking: isWorking,
            compactionCount: stepSummary.compactionCount
        )
    }

    private func estimateCostUSD(modelName: String, inputTokens: Int, cachedTokens: Int, outputTokens: Int) -> Double {
        let lower = modelName.lowercased()
        let (inPerM, cachePerM, outPerM): (Double, Double, Double) = {
            if lower.contains("opus") { return (15.0, 1.5, 75.0) }
            if lower.contains("sonnet") { return (3.0, 0.3, 15.0) }
            if lower.contains("flash") { return (0.3, 0.075, 2.5) }
            return (2.0, 0.2, 12.0)
        }()
        return (Double(inputTokens) * inPerM + Double(cachedTokens) * cachePerM + Double(outputTokens) * outPerM) / 1_000_000.0
    }

    // MARK: - SQLite Column Helpers

    private func readBlob(_ stmt: OpaquePointer, col: Int32) -> Data? {
        guard sqlite3_column_type(stmt, col) != SQLITE_NULL else { return nil }
        let byteCount = Int(sqlite3_column_bytes(stmt, col))
        guard byteCount > 0, let ptr = sqlite3_column_blob(stmt, col) else { return nil }
        return Data(bytes: ptr, count: byteCount)
    }

    private func readText(_ stmt: OpaquePointer, col: Int32) -> String {
        guard let cStr = sqlite3_column_text(stmt, col) else { return "" }
        return String(cString: cStr)
    }
}
