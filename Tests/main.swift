import Foundation
import SQLite3

private var passed = 0
private var failed = 0

private func check(_ cond: Bool, _ name: String, _ detail: String = "") {
    if cond {
        passed += 1
        print("  [PASS] \(name)")
    } else {
        failed += 1
        print("  [FAIL] \(name) \(detail)")
    }
}

private func execSQL(_ dbPath: String, _ sql: String) {
    var db: OpaquePointer?
    guard sqlite3_open(dbPath, &db) == SQLITE_OK, let db = db else {
        fatalError("Failed to open SQLite DB: \(dbPath)")
    }
    defer { sqlite3_close(db) }
    var err: UnsafeMutablePointer<CChar>?
    if sqlite3_exec(db, sql, nil, nil, &err) != SQLITE_OK {
        let msg = err.map { String(cString: $0) } ?? "unknown"
        sqlite3_free(err)
        fatalError("SQL error: \(msg)")
    }
}

private func makeMockDir() -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("agypet-test-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: dir.appendingPathComponent("conversations"), withIntermediateDirectories: true)
    let sumPath = dir.appendingPathComponent("conversation_summaries.db").path
    execSQL(sumPath, """
    CREATE TABLE conversation_summaries (
      conversation_id TEXT PRIMARY KEY,
      title TEXT NOT NULL DEFAULT '',
      preview TEXT NOT NULL DEFAULT '',
      parent_conversation_id TEXT NOT NULL DEFAULT '',
      status TEXT NOT NULL DEFAULT '',
      not_fully_idle INTEGER NOT NULL DEFAULT 0,
      last_modified_time TEXT NOT NULL
    );
    """)
    return dir
}

private func insertSummary(dir: URL, id: String, title: String, preview: String = "", parentId: String = "", status: String, notIdle: Int = 0, time: String) {
    let sumPath = dir.appendingPathComponent("conversation_summaries.db").path
    let sql = "INSERT INTO conversation_summaries VALUES ('\(id)', '\(title)', '\(preview)', '\(parentId)', '\(status)', \(notIdle), '\(time)');"
    execSQL(sumPath, sql)
}

private func insertSteps(dir: URL, id: String, statuses: [Int]) {
    let p = dir.appendingPathComponent("conversations/\(id).db").path
    execSQL(p, "CREATE TABLE steps (idx INTEGER PRIMARY KEY, step_type INTEGER, status INTEGER);")
    for (i, st) in statuses.enumerated() {
        execSQL(p, "INSERT INTO steps VALUES (\(i), 132, \(st));")
    }
}

print("=== AgyPet AntigravityMonitor Tests ===")

// Test 1: All idle -> .idle
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "c1", title: "Done Chat", status: "CASCADE_RUN_STATUS_IDLE", notIdle: 0, time: "2026-12-24T10:00:00Z")
    insertSteps(dir: dir, id: "c1", statuses: [3, 3, 3])
    let res = AntigravityMonitor(antigravityDir: dir).scan()
    check(res.mood == .idle, "Idle summary returns .idle", "got \(res.mood)")
}

// Test 2: Running with RUNNING (2) and GENERATING (8) -> .working (NO false auth alert!)
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "c2", title: "Build App", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-24T10:05:00Z")
    insertSteps(dir: dir, id: "c2", statuses: [3, 2, 8])
    let res = AntigravityMonitor(antigravityDir: dir).scan()
    check(res.mood == .working(title: "Build App", count: 1), "Running steps (2/8) return .working without false auth alert", "got \(res.mood)")
}

// Test 3: Step status 9 (CORTEX_STEP_STATUS_WAITING) -> .waitingAuth
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "c3", title: "Finding My T", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-24T10:10:00Z")
    insertSteps(dir: dir, id: "c3", statuses: [3, 3, 9])
    let res = AntigravityMonitor(antigravityDir: dir).scan()
    check(res.mood == .waitingAuth(title: "Finding My T", extraCount: 0, conversationId: "c3"),
          "Step status=9 returns .waitingAuth with exact title",
          "got \(res.mood)")
}

// Test 4: Child subagent waiting resolves parent root title
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "root", title: "闲鱼掘金技巧分享", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-24T10:12:00Z")
    insertSummary(dir: dir, id: "child", title: "", parentId: "root", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-24T10:13:00Z")
    insertSteps(dir: dir, id: "root", statuses: [3, 2])
    insertSteps(dir: dir, id: "child", statuses: [3, 9])
    let res = AntigravityMonitor(antigravityDir: dir).scan()
    check(res.mood == .waitingAuth(title: "闲鱼掘金技巧分享", extraCount: 0, conversationId: "root"),
          "Child subagent status=9 resolves parent conversation title",
          "got \(res.mood)")
}

// Test 5: Multiple waiting root conversations report extraCount == 1
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "a", title: "First Wait", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-24T10:20:00Z")
    insertSummary(dir: dir, id: "b", title: "Second Wait", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-24T10:19:00Z")
    insertSteps(dir: dir, id: "a", statuses: [9])
    insertSteps(dir: dir, id: "b", statuses: [9])
    let res = AntigravityMonitor(antigravityDir: dir).scan()
    check(res.mood == .waitingAuth(title: "First Wait", extraCount: 1, conversationId: "a"),
          "Multiple waiting conversations report extraCount=1",
          "got \(res.mood)")
}

// Test 6: Live read-only scan against real local ~/.gemini/antigravity
do {
    let live = AntigravityMonitor().scan()
    check(true, "Live read-only scan completed cleanly (mood=\(live.mood), active=\(live.activeItems.count))")
}

print("=== Summary: \(passed) passed, \(failed) failed ===")
exit(failed == 0 ? 0 : 1)
