import Foundation
import SQLite3

public enum PetMood: Equatable, Sendable {
    case idle
    case working(title: String, count: Int)
    case waitingAuth(headline: String, title: String, extraCount: Int, conversationId: String)
    case completed(title: String)

    public var isWaitingAuth: Bool {
        if case .waitingAuth = self { return true }
        return false
    }

    public var shortTitle: String {
        switch self {
        case .idle:
            return "空闲中"
        case .working(let title, _), .waitingAuth(_, let title, _, _), .completed(let title):
            return Self.truncate(title, maxChars: 14)
        }
    }

    public static func truncate(_ raw: String, maxChars: Int) -> String {
        let clean = raw.replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.count <= maxChars { return clean }
        let idx = clean.index(clean.startIndex, offsetBy: maxChars)
        return String(clean[..<idx])
    }
}

public struct ConversationStatusItem: Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let isWaitingAuth: Bool
    public let isRunning: Bool
    public let waitingHeadline: String?

    public init(
        id: String,
        title: String,
        isWaitingAuth: Bool,
        isRunning: Bool,
        waitingHeadline: String? = nil
    ) {
        self.id = id
        self.title = title
        self.isWaitingAuth = isWaitingAuth
        self.isRunning = isRunning
        self.waitingHeadline = waitingHeadline
    }
}

public struct ScanResult: Sendable, Equatable {
    public let mood: PetMood
    public let activeItems: [ConversationStatusItem]

    public init(mood: PetMood, activeItems: [ConversationStatusItem]) {
        self.mood = mood
        self.activeItems = activeItems
    }
}

private struct SummaryRow {
    let id: String
    let title: String
    let preview: String
    let parentId: String
    let status: String
    let notFullyIdle: Bool
}

public final class AntigravityMonitor: @unchecked Sendable {
    public let antigravityDir: URL
    private let lock = NSLock()
    private var runningStepFirstSeen: [String: Date] = [:]

    /// Protobuf CortexStepStatus integer values
    public static let pendingStepStatusCode: Int32 = 1
    public static let runningStepStatusCode: Int32 = 2
    public static let waitingStepStatusCode: Int32 = 9
    public static let queuedStepStatusCode: Int32 = 11

    public init(antigravityDir: URL = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".gemini/antigravity")) {
        self.antigravityDir = antigravityDir
    }

    public func scan(now: Date = Date()) -> ScanResult {
        let summaryPath = antigravityDir.appendingPathComponent("conversation_summaries.db").path
        guard FileManager.default.fileExists(atPath: summaryPath),
              let sumDb = openReadOnly(dbPath: summaryPath) else {
            return ScanResult(mood: .idle, activeItems: [])
        }
        defer { sqlite3_close(sumDb) }

        // 1. Collect all active rows (no LIMIT) + top 10 most recently modified rows
        let activeRows = querySummaryRows(
            db: sumDb,
            sql: """
            SELECT conversation_id, title, preview, parent_conversation_id, status, not_fully_idle
            FROM conversation_summaries
            WHERE status != 'CASCADE_RUN_STATUS_IDLE' OR not_fully_idle != 0
            ORDER BY last_modified_time DESC;
            """
        )
        let recentRows = querySummaryRows(
            db: sumDb,
            sql: """
            SELECT conversation_id, title, preview, parent_conversation_id, status, not_fully_idle
            FROM conversation_summaries
            ORDER BY last_modified_time DESC
            LIMIT 10;
            """
        )

        var rowCache: [String: SummaryRow] = [:]
        var candidates: [SummaryRow] = []
        var seenCandidateIds: Set<String> = []

        for r in activeRows + recentRows {
            rowCache[r.id] = r
            if seenCandidateIds.insert(r.id).inserted {
                candidates.append(r)
            }
        }

        // Also include any conversation DB/WAL modified in the last 10 minutes
        let convsDir = antigravityDir.appendingPathComponent("conversations")
        if let files = try? FileManager.default.contentsOfDirectory(atPath: convsDir.path) {
            let tenMinAgo = now.addingTimeInterval(-600)
            for fname in files where fname.hasSuffix(".db") {
                let cid = String(fname.dropLast(3))
                if seenCandidateIds.contains(cid) { continue }
                let mtime = latestWriteDate(convId: cid)
                if let m = mtime, m >= tenMinAgo {
                    if let row = lookupSummaryRow(db: sumDb, id: cid, cache: &rowCache) {
                        seenCandidateIds.insert(cid)
                        candidates.append(row)
                    }
                }
            }
        }

        func resolveRoot(for row: SummaryRow) -> SummaryRow {
            var current = row
            var depth = 0
            while !current.parentId.isEmpty, depth < 5 {
                guard let parent = lookupSummaryRow(db: sumDb, id: current.parentId, cache: &rowCache) else {
                    break
                }
                current = parent
                depth += 1
            }
            return current
        }

        func displayTitle(for row: SummaryRow) -> String {
            let t = row.title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { return t }
            let p = row.preview
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first(where: { !$0.isEmpty }) ?? ""
            if !p.isEmpty { return p }
            return "未命名对话"
        }

        var rootWaitingHeadline: [String: String] = [:]
        var rootRunning: [String: Bool] = [:]
        var rootTitle: [String: String] = [:]
        var orderedRoots: [String] = []
        var liveRunningKeys: Set<String> = []

        for row in candidates {
            let root = resolveRoot(for: row)
            if rootTitle[root.id] == nil {
                rootTitle[root.id] = displayTitle(for: root)
                orderedRoots.append(root.id)
            }

            let isActive = (row.status != "CASCADE_RUN_STATUS_IDLE" && !row.status.isEmpty) || row.notFullyIdle
            if isActive {
                rootRunning[root.id] = true
            }

            let convDbPath = convsDir.appendingPathComponent("\(row.id).db").path
            guard FileManager.default.fileExists(atPath: convDbPath) else { continue }

            let fileIdleSeconds: TimeInterval
            if let lastWrite = latestWriteDate(convId: row.id) {
                fileIdleSeconds = max(0, now.timeIntervalSince(lastWrite))
            } else {
                fileIdleSeconds = 0
            }

            if let headline = inspectWaitingStep(
                convId: row.id,
                dbPath: convDbPath,
                fileIdleSeconds: fileIdleSeconds,
                now: now,
                liveRunningKeys: &liveRunningKeys
            ) {
                if rootWaitingHeadline[root.id] == nil {
                    rootWaitingHeadline[root.id] = headline
                }
                rootRunning[root.id] = true
            }
        }

        // Prune first-seen timestamps for steps no longer running
        lock.lock()
        runningStepFirstSeen = runningStepFirstSeen.filter { liveRunningKeys.contains($0.key) }
        lock.unlock()

        var waitingItems: [ConversationStatusItem] = []
        var runningItems: [ConversationStatusItem] = []
        for rootId in orderedRoots {
            let title = rootTitle[rootId] ?? "未命名对话"
            if let headline = rootWaitingHeadline[rootId] {
                waitingItems.append(
                    ConversationStatusItem(
                        id: rootId,
                        title: title,
                        isWaitingAuth: true,
                        isRunning: true,
                        waitingHeadline: headline
                    )
                )
            } else if rootRunning[rootId] == true {
                runningItems.append(
                    ConversationStatusItem(
                        id: rootId,
                        title: title,
                        isWaitingAuth: false,
                        isRunning: true
                    )
                )
            }
        }

        let activeItems = waitingItems + runningItems
        if let firstWaiting = waitingItems.first {
            return ScanResult(
                mood: .waitingAuth(
                    headline: firstWaiting.waitingHeadline ?? "⏸ 有操作等你授权确认",
                    title: firstWaiting.title,
                    extraCount: max(0, waitingItems.count - 1),
                    conversationId: firstWaiting.id
                ),
                activeItems: activeItems
            )
        }
        if let firstRunning = runningItems.first {
            return ScanResult(
                mood: .working(title: firstRunning.title, count: runningItems.count),
                activeItems: activeItems
            )
        }
        return ScanResult(mood: .idle, activeItems: [])
    }

    private func inspectWaitingStep(
        convId: String,
        dbPath: String,
        fileIdleSeconds: TimeInterval,
        now: Date,
        liveRunningKeys: inout Set<String>
    ) -> String? {
        guard let db = openReadOnly(dbPath: dbPath) else { return nil }
        defer { sqlite3_close(db) }

        let sql = "SELECT idx, step_type, status, length(permissions), step_payload FROM steps ORDER BY idx DESC LIMIT 10;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let prepared = stmt else {
            return nil
        }
        defer { sqlite3_finalize(prepared) }

        while sqlite3_step(prepared) == SQLITE_ROW {
            let idx = sqlite3_column_int(prepared, 0)
            let status = sqlite3_column_int(prepared, 2)
            let permLen = sqlite3_column_int(prepared, 3)

            let isPotentiallyWaiting = status == Self.waitingStepStatusCode
                || status == Self.runningStepStatusCode
                || ((status == Self.pendingStepStatusCode || status == Self.queuedStepStatusCode) && permLen > 0)
            guard isPotentiallyWaiting else { continue }

            let snippet = extractPrintableSnippet(stmt: prepared, col: 4, maxBytes: 4096)

            // Rule A: Explicit WAITING (status=9) or populated permissions blob -> immediate trigger
            if status == Self.waitingStepStatusCode
                || ((status == Self.pendingStepStatusCode || status == Self.runningStepStatusCode || status == Self.queuedStepStatusCode) && permLen > 0) {
                return explicitWaitingHeadline(for: snippet)
            }

            // Rule B: In-flight interactive tool calls that remain status=2 while waiting for user Submit
            if status == Self.runningStepStatusCode {
                let key = "\(convId):\(idx)"
                liveRunningKeys.insert(key)

                lock.lock()
                let firstSeen: Date
                if let existing = runningStepFirstSeen[key] {
                    firstSeen = existing
                } else {
                    runningStepFirstSeen[key] = now
                    firstSeen = now
                }
                lock.unlock()

                let inMemorySeconds = max(0, now.timeIntervalSince(firstSeen))
                let stalledSeconds = max(inMemorySeconds, fileIdleSeconds)

                if snippet.contains("ask_question") {
                    return "💬 AI 提了个问题等你选"
                }

                if snippet.contains("webview_browser") {
                    let isUploadCall = snippet.contains("setInputFiles")
                        || snippet.contains("setFiles")
                        || snippet.contains("filechooser")
                        || snippet.contains("browser_sandbox/uploads")
                    if isUploadCall && stalledSeconds >= 4.0 {
                        return "📤 等你点 Submit 传文件"
                    }
                    if stalledSeconds >= 20.0 {
                        return "🌐 浏览器子代理等你放行"
                    }
                }
            }
        }
        return nil
    }

    private func explicitWaitingHeadline(for snippet: String) -> String {
        if snippet.contains("run_command") {
            return "🔒 终端命令等你点允许"
        }
        if snippet.contains("ask_question") {
            return "💬 AI 提了个问题等你选"
        }
        if snippet.contains("webview_browser") {
            return "🌐 浏览器等你点确认"
        }
        return "⏸ 有操作等你授权确认"
    }

    private func extractPrintableSnippet(stmt: OpaquePointer, col: Int32, maxBytes: Int) -> String {
        let totalBytes = Int(sqlite3_column_bytes(stmt, col))
        guard totalBytes > 0, let rawPtr = sqlite3_column_blob(stmt, col) else { return "" }
        let count = min(totalBytes, maxBytes)
        let bytes = rawPtr.assumingMemoryBound(to: UInt8.self)
        var chars: [UInt8] = []
        chars.reserveCapacity(count)
        for i in 0..<count {
            let b = bytes[i]
            if b >= 32 && b < 127 {
                chars.append(b)
            } else {
                chars.append(32) // space separator
            }
        }
        return String(bytes: chars, encoding: .ascii) ?? ""
    }

    private func latestWriteDate(convId: String) -> Date? {
        let fm = FileManager.default
        let dbPath = antigravityDir.appendingPathComponent("conversations/\(convId).db").path
        let walPath = dbPath + "-wal"
        let dbDate = (try? fm.attributesOfItem(atPath: dbPath)[.modificationDate]) as? Date
        let walDate = (try? fm.attributesOfItem(atPath: walPath)[.modificationDate]) as? Date
        switch (dbDate, walDate) {
        case (let a?, let b?): return max(a, b)
        case (let a?, nil): return a
        case (nil, let b?): return b
        case (nil, nil): return nil
        }
    }

    private func openReadOnly(dbPath: String) -> OpaquePointer? {
        var db: OpaquePointer?
        let escaped = dbPath.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? dbPath
        let uri = "file:\(escaped)?mode=ro"
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX
        let rc = sqlite3_open_v2(uri, &db, flags, nil)
        guard rc == SQLITE_OK, let opened = db else {
            if let db = db { sqlite3_close(db) }
            return nil
        }
        sqlite3_busy_timeout(opened, 100)
        return opened
    }

    private func querySummaryRows(db: OpaquePointer, sql: String) -> [SummaryRow] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let prepared = stmt else {
            return []
        }
        defer { sqlite3_finalize(prepared) }

        var rows: [SummaryRow] = []
        while sqlite3_step(prepared) == SQLITE_ROW {
            let row = readSummaryRow(prepared)
            if !row.id.isEmpty {
                rows.append(row)
            }
        }
        return rows
    }

    private func lookupSummaryRow(db: OpaquePointer, id: String, cache: inout [String: SummaryRow]) -> SummaryRow? {
        if let hit = cache[id] { return hit }
        let sql = """
        SELECT conversation_id, title, preview, parent_conversation_id, status, not_fully_idle
        FROM conversation_summaries
        WHERE conversation_id = ?
        LIMIT 1;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let prepared = stmt else {
            return nil
        }
        defer { sqlite3_finalize(prepared) }

        let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(prepared, 1, id, -1, SQLITE_TRANSIENT)
        if sqlite3_step(prepared) == SQLITE_ROW {
            let row = readSummaryRow(prepared)
            cache[id] = row
            return row
        }
        return nil
    }

    private func readSummaryRow(_ prepared: OpaquePointer) -> SummaryRow {
        SummaryRow(
            id: columnString(prepared, 0),
            title: columnString(prepared, 1),
            preview: columnString(prepared, 2),
            parentId: columnString(prepared, 3),
            status: columnString(prepared, 4),
            notFullyIdle: sqlite3_column_int(prepared, 5) != 0
        )
    }

    private func columnString(_ stmt: OpaquePointer, _ col: Int32) -> String {
        guard let cStr = sqlite3_column_text(stmt, col) else { return "" }
        return String(cString: cStr)
    }
}
