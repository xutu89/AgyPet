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
    public let isTransientFailure: Bool

    public init(mood: PetMood, activeItems: [ConversationStatusItem], isTransientFailure: Bool = false) {
        self.mood = mood
        self.activeItems = activeItems
        self.isTransientFailure = isTransientFailure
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

private struct ConvInspectionCacheKey: Equatable {
    let dbMtime: Date?
    let walMtime: Date?
    let status: String
    let notFullyIdle: Bool
}

private struct ConvInspectionCacheValue {
    let key: ConvInspectionCacheKey
    let cachedHeadline: String?
    let needsLiveRecheck: Bool
}

public final class AntigravityMonitor: @unchecked Sendable {
    public let antigravityDir: URL
    private let lock = NSLock()
    private var runningStepFirstSeen: [String: Date] = [:]
    private var convCache: [String: ConvInspectionCacheValue] = [:]

    /// Protobuf CortexStepStatus integer values
    public static let pendingStepStatusCode: Int32 = 1
    public static let runningStepStatusCode: Int32 = 2
    public static let waitingStepStatusCode: Int32 = 9
    public static let queuedStepStatusCode: Int32 = 11

    /// Thresholds calibrated against 2,229 real webview_browser steps:
    /// - Non-interactive Playwright scripts enforce a 30s OP_TIMEOUT (+ up to ~10s HUD/screenshot overhead, max observed 40.0s across 2,117 non-upload steps).
    /// - Genuine host permission modals hold status=2 indefinitely outside the 30s script timer (>= 45s).
    public static let browserUploadAlertDelaySeconds: TimeInterval = 4.0
    public static let browserApprovalAlertDelaySeconds: TimeInterval = 45.0

    private static let uploadMarkers: [Data] = [
        Data("upload_files".utf8),
        Data("setInputFiles".utf8),
        Data("setFiles".utf8),
        Data("filechooser".utf8),
        Data("fileChooser".utf8),
        Data("browser_sandbox/uploads".utf8)
    ]
    private static let preApprovedNextStepMarker = Data("for the next webview_browser step".utf8)

    public init(antigravityDir: URL = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".gemini/antigravity")) {
        self.antigravityDir = antigravityDir
    }

    public var hasDataStore: Bool {
        FileManager.default.fileExists(atPath: antigravityDir.appendingPathComponent("conversation_summaries.db").path)
    }

    public func scan(now: Date = Date()) -> ScanResult {
        let summaryPath = antigravityDir.appendingPathComponent("conversation_summaries.db").path
        guard FileManager.default.fileExists(atPath: summaryPath) else {
            return ScanResult(mood: .idle, activeItems: [], isTransientFailure: false)
        }
        guard let sumDb = openReadOnly(dbPath: summaryPath) else {
            return ScanResult(mood: .idle, activeItems: [], isTransientFailure: true)
        }
        defer { sqlite3_close(sumDb) }

        // 1. Collect all active rows (no LIMIT) + top 10 most recently modified rows
        guard let activeRows = querySummaryRows(
            db: sumDb,
            sql: """
            SELECT conversation_id, title, preview, parent_conversation_id, status, not_fully_idle
            FROM conversation_summaries
            WHERE status != 'CASCADE_RUN_STATUS_IDLE' OR not_fully_idle != 0
            ORDER BY last_modified_time DESC;
            """
        ), let recentRows = querySummaryRows(
            db: sumDb,
            sql: """
            SELECT conversation_id, title, preview, parent_conversation_id, status, not_fully_idle
            FROM conversation_summaries
            ORDER BY last_modified_time DESC
            LIMIT 10;
            """
        ) else {
            return ScanResult(mood: .idle, activeItems: [], isTransientFailure: true)
        }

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
        var seenCacheIds: Set<String> = []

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
            seenCacheIds.insert(row.id)

            let (dbMtime, walMtime) = writeDates(convId: row.id)
            let cacheKey = ConvInspectionCacheKey(
                dbMtime: dbMtime,
                walMtime: walMtime,
                status: row.status,
                notFullyIdle: row.notFullyIdle
            )

            lock.lock()
            let cached = convCache[row.id]
            lock.unlock()

            let headline: String?
            if let cached = cached, cached.key == cacheKey, !cached.needsLiveRecheck {
                headline = cached.cachedHeadline
            } else {
                let lastWrite: Date?
                switch (dbMtime, walMtime) {
                case (let a?, let b?): lastWrite = max(a, b)
                case (let a?, nil): lastWrite = a
                case (nil, let b?): lastWrite = b
                case (nil, nil): lastWrite = nil
                }
                let fileIdleSeconds = lastWrite.map { max(0, now.timeIntervalSince($0)) } ?? 0
                let (foundHeadline, hasPendingInteractive) = inspectWaitingStep(
                    convId: row.id,
                    dbPath: convDbPath,
                    fileIdleSeconds: fileIdleSeconds,
                    now: now,
                    liveRunningKeys: &liveRunningKeys
                )
                headline = foundHeadline
                lock.lock()
                convCache[row.id] = ConvInspectionCacheValue(
                    key: cacheKey,
                    cachedHeadline: foundHeadline,
                    needsLiveRecheck: hasPendingInteractive
                )
                lock.unlock()
            }

            if let headline = headline {
                if rootWaitingHeadline[root.id] == nil {
                    rootWaitingHeadline[root.id] = headline
                }
                rootRunning[root.id] = true
            }
        }

        // Prune first-seen timestamps and file cache for conversations no longer tracked
        lock.lock()
        runningStepFirstSeen = runningStepFirstSeen.filter { liveRunningKeys.contains($0.key) }
        if convCache.count > 64 {
            convCache = convCache.filter { seenCacheIds.contains($0.key) }
        }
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
    ) -> (headline: String?, needsLiveRecheck: Bool) {
        guard let db = openReadOnly(dbPath: dbPath) else { return (nil, true) }
        defer { sqlite3_close(db) }

        let sql = "SELECT idx, step_type, status, length(permissions), step_payload FROM steps ORDER BY idx DESC LIMIT 10;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let prepared = stmt else {
            return (nil, true)
        }
        defer { sqlite3_finalize(prepared) }

        var needsRecheck = false
        while sqlite3_step(prepared) == SQLITE_ROW {
            let idx = sqlite3_column_int(prepared, 0)
            let status = sqlite3_column_int(prepared, 2)
            let permLen = sqlite3_column_int(prepared, 3)

            let isPotentiallyWaiting = status == Self.waitingStepStatusCode
                || status == Self.runningStepStatusCode
                || ((status == Self.pendingStepStatusCode || status == Self.queuedStepStatusCode) && permLen > 0)
            guard isPotentiallyWaiting else { continue }

            let (toolName, hasUploadMarker) = inspectStepPayload(stmt: prepared, col: 4)

            // Rule A: Explicit WAITING (status=9) or populated permissions blob -> immediate trigger
            if status == Self.waitingStepStatusCode
                || ((status == Self.pendingStepStatusCode || status == Self.runningStepStatusCode || status == Self.queuedStepStatusCode) && permLen > 0) {
                return (explicitWaitingHeadline(for: toolName), false)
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

                if toolName == "ask_question" {
                    return ("💬 AI 提了个问题等你选", false)
                }

                if toolName == "webview_browser" {
                    let isUnapprovedUpload = hasUploadMarker
                        && !wasPreviousBrowserStepPreApproved(db: db, beforeIdx: idx)
                    if isUnapprovedUpload && stalledSeconds >= Self.browserUploadAlertDelaySeconds {
                        return ("📤 等你点 Submit 传文件", false)
                    }
                    if stalledSeconds >= Self.browserApprovalAlertDelaySeconds {
                        return ("🌐 浏览器子代理等你放行", false)
                    }
                    // Keep rechecking because stalledSeconds advances even when mtime doesn't change
                    needsRecheck = true
                }
            }
        }
        return (nil, needsRecheck)
    }

    private func explicitWaitingHeadline(for toolName: String) -> String {
        switch toolName {
        case "run_command":
            return "🔒 终端命令等你点允许"
        case "ask_question":
            return "💬 AI 提了个问题等你选"
        case "webview_browser":
            return "🌐 浏览器等你点确认"
        default:
            return "⏸ 有操作等你授权确认"
        }
    }

    private func wasPreviousBrowserStepPreApproved(db: OpaquePointer, beforeIdx: Int32) -> Bool {
        let sql = "SELECT step_payload FROM steps WHERE idx < ? AND step_type = 132 ORDER BY idx DESC LIMIT 5;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let prepared = stmt else {
            return false
        }
        defer { sqlite3_finalize(prepared) }

        sqlite3_bind_int(prepared, 1, beforeIdx)
        while sqlite3_step(prepared) == SQLITE_ROW {
            let totalBytes = Int(sqlite3_column_bytes(prepared, 0))
            guard totalBytes > 0, let rawPtr = sqlite3_column_blob(prepared, 0) else { continue }
            let toolName = extractToolName(rawPtr: rawPtr, totalBytes: totalBytes)
            guard toolName == "webview_browser" else { continue }
            let payloadNoCopy = Data(
                bytesNoCopy: UnsafeMutableRawPointer(mutating: rawPtr),
                count: totalBytes,
                deallocator: .none
            )
            return payloadNoCopy.range(of: Self.preApprovedNextStepMarker) != nil
        }
        return false
    }

    private func inspectStepPayload(stmt: OpaquePointer, col: Int32) -> (toolName: String, hasUploadMarker: Bool) {
        let totalBytes = Int(sqlite3_column_bytes(stmt, col))
        guard totalBytes > 0, let rawPtr = sqlite3_column_blob(stmt, col) else { return ("", false) }
        let toolName = extractToolName(rawPtr: rawPtr, totalBytes: totalBytes)
        guard toolName == "webview_browser" else { return (toolName, false) }

        let payloadNoCopy = Data(
            bytesNoCopy: UnsafeMutableRawPointer(mutating: rawPtr),
            count: totalBytes,
            deallocator: .none
        )
        let hasUpload = Self.uploadMarkers.contains { payloadNoCopy.range(of: $0) != nil }
        return (toolName, hasUpload)
    }

    private func extractToolName(rawPtr: UnsafeRawPointer, totalBytes: Int) -> String {
        let searchLimit = min(totalBytes, 256)
        let bytes = rawPtr.assumingMemoryBound(to: UInt8.self)

        // Exact protobuf format: "call_<digits>" followed by 0x12 <len> <tool_name> 0x1a <json_args>
        var toolName = ""
        let prefix: [UInt8] = Array("call_".utf8)
        if searchLimit > prefix.count + 4 {
            for i in 0..<(searchLimit - prefix.count - 3) {
                var matched = true
                for k in 0..<prefix.count {
                    if bytes[i + k] != prefix[k] { matched = false; break }
                }
                guard matched else { continue }
                var j = i + prefix.count
                while j < searchLimit && bytes[j] >= 48 && bytes[j] <= 57 { j += 1 }
                guard j < searchLimit - 2 else { continue }
                if bytes[j] == 0x12 {
                    let nameLen = Int(bytes[j + 1])
                    let start = j + 2
                    let end = start + nameLen
                    if nameLen > 0 && nameLen < 64 && end <= totalBytes {
                        let slice = (start..<end).map { bytes[$0] }
                        if let name = String(bytes: slice, encoding: .ascii),
                           name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) {
                            toolName = name
                            break
                        }
                    }
                }
            }
        }

        // Fallback for synthetic plain-text test blobs like "call_4 ask_question ..."
        if toolName.isEmpty {
            var chars: [UInt8] = []
            chars.reserveCapacity(searchLimit)
            for i in 0..<searchLimit {
                let b = bytes[i]
                chars.append((b >= 32 && b < 127) ? b : 32)
            }
            let printable = String(bytes: chars, encoding: .ascii) ?? ""
            let tokens = printable.split(whereSeparator: { $0 == " " })
            if let callIdx = tokens.firstIndex(where: { $0.hasPrefix("call_") }),
               callIdx + 1 < tokens.count {
                let candidate = String(tokens[callIdx + 1])
                if candidate.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) {
                    toolName = candidate
                }
            }
        }
        return toolName
    }

    private func writeDates(convId: String) -> (Date?, Date?) {
        let fm = FileManager.default
        let dbPath = antigravityDir.appendingPathComponent("conversations/\(convId).db").path
        let walPath = dbPath + "-wal"
        let dbDate = (try? fm.attributesOfItem(atPath: dbPath)[.modificationDate]) as? Date
        let walDate = (try? fm.attributesOfItem(atPath: walPath)[.modificationDate]) as? Date
        return (dbDate, walDate)
    }

    private func latestWriteDate(convId: String) -> Date? {
        let (dbDate, walDate) = writeDates(convId: convId)
        switch (dbDate, walDate) {
        case (let a?, let b?): return max(a, b)
        case (let a?, nil): return a
        case (nil, let b?): return b
        case (nil, nil): return nil
        }
    }

    private func openReadOnly(dbPath: String) -> OpaquePointer? {
        var db: OpaquePointer?
        // WAL mode requires READWRITE fd for -shm mmap read-locks; PRAGMA query_only=ON enforces strict engine-level read-only safety.
        var rc = sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOMUTEX, nil)
        if rc != SQLITE_OK {
            if let db = db { sqlite3_close(db) }
            db = nil
            rc = sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil)
        }
        guard rc == SQLITE_OK, let opened = db else {
            if let db = db { sqlite3_close(db) }
            return nil
        }
        sqlite3_busy_timeout(opened, 250)
        sqlite3_exec(opened, "PRAGMA query_only = ON;", nil, nil, nil)
        return opened
    }

    private func querySummaryRows(db: OpaquePointer, sql: String) -> [SummaryRow]? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let prepared = stmt else {
            return nil
        }
        defer { sqlite3_finalize(prepared) }

        var rows: [SummaryRow] = []
        while true {
            let stepRc = sqlite3_step(prepared)
            if stepRc == SQLITE_ROW {
                let row = readSummaryRow(prepared)
                if !row.id.isEmpty {
                    rows.append(row)
                }
            } else if stepRc == SQLITE_DONE {
                return rows
            } else {
                // Transient SQLITE_BUSY / SQLITE_LOCKED / SQLITE_CANTOPEN
                return nil
            }
        }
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
