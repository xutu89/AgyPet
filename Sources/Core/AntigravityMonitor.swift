import Foundation
import SQLite3

public enum PetMood: Equatable, Sendable {
    case idle
    case working(title: String, count: Int)
    case waitingAuth(title: String, extraCount: Int, conversationId: String)
    case completed(title: String)

    public var isWaitingAuth: Bool {
        if case .waitingAuth = self { return true }
        return false
    }

    public var shortTitle: String {
        switch self {
        case .idle:
            return "空闲中"
        case .working(let title, _), .waitingAuth(let title, _, _), .completed(let title):
            return Self.truncate(title, maxChars: 16)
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

    public init(id: String, title: String, isWaitingAuth: Bool, isRunning: Bool) {
        self.id = id
        self.title = title
        self.isWaitingAuth = isWaitingAuth
        self.isRunning = isRunning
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

    /// Protobuf CortexStepStatus integer value for CORTEX_STEP_STATUS_WAITING
    public static let waitingStepStatusCode: Int32 = 9

    public init(antigravityDir: URL = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".gemini/antigravity")) {
        self.antigravityDir = antigravityDir
    }

    public func scan() -> ScanResult {
        let summaryPath = antigravityDir.appendingPathComponent("conversation_summaries.db").path
        guard FileManager.default.fileExists(atPath: summaryPath) else {
            return ScanResult(mood: .idle, activeItems: [])
        }

        let rows = readSummaryRows(dbPath: summaryPath)
        guard !rows.isEmpty else {
            return ScanResult(mood: .idle, activeItems: [])
        }

        let byId = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })

        func resolveRoot(for row: SummaryRow) -> SummaryRow {
            var current = row
            var depth = 0
            while !current.parentId.isEmpty, depth < 5, let parent = byId[current.parentId] {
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

        // Candidate conversations: all non-idle/active rows plus top 3 most recently modified
        var candidates: [SummaryRow] = []
        var seenCandidateIds: Set<String> = []
        for (index, row) in rows.enumerated() {
            let active = (row.status != "CASCADE_RUN_STATUS_IDLE" && !row.status.isEmpty) || row.notFullyIdle
            if active || index < 3 {
                if seenCandidateIds.insert(row.id).inserted {
                    candidates.append(row)
                }
            }
        }

        var rootWaiting: [String: Bool] = [:]
        var rootRunning: [String: Bool] = [:]
        var rootTitle: [String: String] = [:]
        var orderedRoots: [String] = []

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

            let convDbPath = antigravityDir
                .appendingPathComponent("conversations")
                .appendingPathComponent("\(row.id).db").path
            if FileManager.default.fileExists(atPath: convDbPath),
               hasWaitingStep(dbPath: convDbPath) {
                rootWaiting[root.id] = true
                rootRunning[root.id] = true
            }
        }

        var waitingItems: [ConversationStatusItem] = []
        var runningItems: [ConversationStatusItem] = []
        for rootId in orderedRoots {
            let title = rootTitle[rootId] ?? "未命名对话"
            let waiting = rootWaiting[rootId] == true
            let running = rootRunning[rootId] == true
            if waiting {
                waitingItems.append(ConversationStatusItem(id: rootId, title: title, isWaitingAuth: true, isRunning: true))
            } else if running {
                runningItems.append(ConversationStatusItem(id: rootId, title: title, isWaitingAuth: false, isRunning: true))
            }
        }

        let activeItems = waitingItems + runningItems
        if let firstWaiting = waitingItems.first {
            return ScanResult(
                mood: .waitingAuth(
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

    private func readSummaryRows(dbPath: String) -> [SummaryRow] {
        guard let db = openReadOnly(dbPath: dbPath) else { return [] }
        defer { sqlite3_close(db) }

        let sql = """
        SELECT conversation_id, title, preview, parent_conversation_id, status, not_fully_idle
        FROM conversation_summaries
        ORDER BY last_modified_time DESC
        LIMIT 80;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let prepared = stmt else {
            return []
        }
        defer { sqlite3_finalize(prepared) }

        var rows: [SummaryRow] = []
        while sqlite3_step(prepared) == SQLITE_ROW {
            let id = columnString(prepared, 0)
            let title = columnString(prepared, 1)
            let preview = columnString(prepared, 2)
            let parentId = columnString(prepared, 3)
            let status = columnString(prepared, 4)
            let notIdle = sqlite3_column_int(prepared, 5) != 0
            if !id.isEmpty {
                rows.append(SummaryRow(id: id, title: title, preview: preview, parentId: parentId, status: status, notFullyIdle: notIdle))
            }
        }
        return rows
    }

    private func hasWaitingStep(dbPath: String) -> Bool {
        guard let db = openReadOnly(dbPath: dbPath) else { return false }
        defer { sqlite3_close(db) }

        let sql = "SELECT status FROM steps ORDER BY idx DESC LIMIT 15;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let prepared = stmt else {
            return false
        }
        defer { sqlite3_finalize(prepared) }

        while sqlite3_step(prepared) == SQLITE_ROW {
            let status = sqlite3_column_int(prepared, 0)
            if status == Self.waitingStepStatusCode {
                return true
            }
        }
        return false
    }

    private func columnString(_ stmt: OpaquePointer, _ col: Int32) -> String {
        guard let cStr = sqlite3_column_text(stmt, col) else { return "" }
        return String(cString: cStr)
    }
}
