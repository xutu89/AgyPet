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

private func insertStepBlob(dbPath: String, idx: Int, stepType: Int, status: Int, payloadText: String) {
    var db: OpaquePointer?
    guard sqlite3_open(dbPath, &db) == SQLITE_OK, let db = db else { fatalError("open failed") }
    defer { sqlite3_close(db) }
    var stmt: OpaquePointer?
    sqlite3_prepare_v2(db, "INSERT INTO steps (idx, step_type, status, permissions, step_payload) VALUES (?, ?, ?, NULL, ?);", -1, &stmt, nil)
    sqlite3_bind_int(stmt, 1, Int32(idx))
    sqlite3_bind_int(stmt, 2, Int32(stepType))
    sqlite3_bind_int(stmt, 3, Int32(status))
    let data = Data(payloadText.utf8)
    _ = data.withUnsafeBytes { rawPtr in
        sqlite3_bind_blob(stmt, 4, rawPtr.baseAddress, Int32(rawPtr.count), unsafeBitCast(-1, to: sqlite3_destructor_type.self))
    }
    sqlite3_step(stmt)
    sqlite3_finalize(stmt)
}

private func setFileMtime(path: String, date: Date) {
    try? FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: path)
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

private func createStepsTable(dir: URL, id: String) -> String {
    let p = dir.appendingPathComponent("conversations/\(id).db").path
    execSQL(p, "CREATE TABLE steps (idx INTEGER PRIMARY KEY, step_type INTEGER, status INTEGER, permissions BLOB, step_payload BLOB);")
    return p
}

print("=== AgyPet AntigravityMonitor & Weather Tests (14 Cases) ===")

let baseNow = Date()

// Test 1: All idle -> .idle
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "c1", title: "已完工对话", status: "CASCADE_RUN_STATUS_IDLE", notIdle: 0, time: "2026-12-24T10:00:00Z")
    let p = createStepsTable(dir: dir, id: "c1")
    insertStepBlob(dbPath: p, idx: 0, stepType: 132, status: 3, payloadText: "run_command done")
    let res = AntigravityMonitor(antigravityDir: dir).scan(now: baseNow)
    check(res.mood == .idle, "1. Idle summary returns .idle", "got \(res.mood)")
}

// Test 2: Long-running run_command (status=2, mtime 60s old) -> .working (NO false alarm on builds!)
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "c2", title: "打包项目", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-24T10:05:00Z")
    let p = createStepsTable(dir: dir, id: "c2")
    insertStepBlob(dbPath: p, idx: 1, stepType: 132, status: 2, payloadText: "call_1 run_command ./gradlew assembleRelease")
    setFileMtime(path: p, date: baseNow.addingTimeInterval(-60))
    let res = AntigravityMonitor(antigravityDir: dir).scan(now: baseNow)
    check(res.mood == .working(title: "打包项目", count: 1), "2. Long-running run_command (60s) stays .working without false alarm", "got \(res.mood)")
}

// Test 3: Fast webview_browser step (status=2, mtime 5s old, no upload) -> .working
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "c3", title: "浏览网页", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-24T10:06:00Z")
    let p = createStepsTable(dir: dir, id: "c3")
    insertStepBlob(dbPath: p, idx: 2, stepType: 132, status: 2, payloadText: "call_2 webview_browser click button")
    setFileMtime(path: p, date: baseNow.addingTimeInterval(-5))
    let res = AntigravityMonitor(antigravityDir: dir).scan(now: baseNow)
    check(res.mood == .working(title: "浏览网页", count: 1), "3. Fast webview_browser step (5s) stays .working", "got \(res.mood)")
}

// Test 4: Explicit WAITING (status=9) run_command -> instant .waitingAuth
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "c4", title: "部署脚本", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-24T10:08:00Z")
    let p = createStepsTable(dir: dir, id: "c4")
    insertStepBlob(dbPath: p, idx: 3, stepType: 132, status: 9, payloadText: "call_3 run_command npm publish")
    let res = AntigravityMonitor(antigravityDir: dir).scan(now: baseNow)
    check(res.mood == .waitingAuth(headline: "🔒 终端命令等你点允许", title: "部署脚本", extraCount: 0, conversationId: "c4"),
          "4. Explicit status=9 run_command triggers lock headline immediately",
          "got \(res.mood)")
}

// Test 5: Active ask_question (status=2) -> instant .waitingAuth
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "c5", title: "选方案对话", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-24T10:09:00Z")
    let p = createStepsTable(dir: dir, id: "c5")
    insertStepBlob(dbPath: p, idx: 4, stepType: 132, status: 2, payloadText: "call_4 ask_question choose option")
    let res = AntigravityMonitor(antigravityDir: dir).scan(now: baseNow)
    check(res.mood == .waitingAuth(headline: "💬 AI 提了个问题等你选", title: "选方案对话", extraCount: 0, conversationId: "c5"),
          "5. Active ask_question (status=2) triggers question headline immediately",
          "got \(res.mood)")
}

// Test 6: Exact Xianyu reproduction! Parent IDLE (nfi=1) + child browser subagent running setInputFiles (6s stalled)
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "root-xy", title: "闲鱼掘金技巧分享", status: "CASCADE_RUN_STATUS_IDLE", notIdle: 1, time: "2026-12-24T10:12:00Z")
    insertSummary(dir: dir, id: "sub-browser", title: "", parentId: "root-xy", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-24T10:13:00Z")
    let rp = createStepsTable(dir: dir, id: "root-xy")
    insertStepBlob(dbPath: rp, idx: 1, stepType: 15, status: 3, payloadText: "waiting on subagent")
    let sp = createStepsTable(dir: dir, id: "sub-browser")
    insertStepBlob(dbPath: sp, idx: 10, stepType: 132, status: 2, payloadText: "call_9 webview_browser await input.setInputFiles(['p06_1.png'])")
    setFileMtime(path: sp, date: baseNow.addingTimeInterval(-6))
    let res = AntigravityMonitor(antigravityDir: dir).scan(now: baseNow)
    check(res.mood == .waitingAuth(headline: "📤 等你点 Submit 传文件", title: "闲鱼掘金技巧分享", extraCount: 0, conversationId: "root-xy"),
          "6. Xianyu browser setInputFiles stalled 6s triggers Submit upload alert with parent title",
          "got \(res.mood)")
}

// Test 7: Normal 30s–38s read-only webview_browser script (Pinduoduo reproduction, within 30s OP_TIMEOUT + HUD) -> stays .working (NO false alarm!)
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "root-pdd", title: "拼多多账号全面体检与话术整理", status: "CASCADE_RUN_STATUS_IDLE", notIdle: 1, time: "2026-12-25T06:36:23Z")
    insertSummary(dir: dir, id: "sub-pdd", title: "", parentId: "root-pdd", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-25T06:49:47Z")
    let sp = createStepsTable(dir: dir, id: "sub-pdd")
    insertStepBlob(dbPath: sp, idx: 338, stepType: 132, status: 2, payloadText: "call_338 webview_browser {\"intention\":\"Read category, attributes, and video status on edit pages\"}")
    setFileMtime(path: sp, date: baseNow.addingTimeInterval(-35))
    let res = AntigravityMonitor(antigravityDir: dir).scan(now: baseNow)
    check(res.mood == .working(title: "拼多多账号全面体检与话术整理", count: 1),
          "7. Normal 35s read-only webview_browser script stays .working without false alarm",
          "got \(res.mood)")
}

// Test 7b: Genuinely stalled webview_browser (>=45s, exceeding 30s OP_TIMEOUT + HUD ceiling) -> browser approval alert
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "root-xy2", title: "闲鱼掘金技巧分享", status: "CASCADE_RUN_STATUS_IDLE", notIdle: 1, time: "2026-12-24T10:14:00Z")
    insertSummary(dir: dir, id: "sub-browser2", title: "", parentId: "root-xy2", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-24T10:15:00Z")
    let sp = createStepsTable(dir: dir, id: "sub-browser2")
    insertStepBlob(dbPath: sp, idx: 12, stepType: 132, status: 2, payloadText: "call_12 webview_browser navigate https://seller.goofish.com")
    setFileMtime(path: sp, date: baseNow.addingTimeInterval(-50))
    let res = AntigravityMonitor(antigravityDir: dir).scan(now: baseNow)
    check(res.mood == .waitingAuth(headline: "🌐 浏览器子代理等你放行", title: "闲鱼掘金技巧分享", extraCount: 0, conversationId: "root-xy2"),
          "7b. Genuinely stalled generic webview_browser (50s) triggers browser alert with parent title",
          "got \(res.mood)")
}

// Test 8: 10-tick isolated WAL concurrent stability test (no dependency on host Antigravity state)
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    let sumPath = dir.appendingPathComponent("conversation_summaries.db").path
    execSQL(sumPath, "PRAGMA journal_mode=WAL;")
    insertSummary(dir: dir, id: "wal-c1", title: "WAL并发测试任务", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-24T10:20:00Z")
    let sp = createStepsTable(dir: dir, id: "wal-c1")
    execSQL(sp, "PRAGMA journal_mode=WAL;")
    insertStepBlob(dbPath: sp, idx: 0, stepType: 132, status: 2, payloadText: "call_0 run_command swift test")

    let mon = AntigravityMonitor(antigravityDir: dir)
    var failedTicks = 0
    var idleTicks = 0
    var lastMood: PetMood = .idle
    var lastCount = 0

    // Keep an open write transaction briefly in parallel to simulate live WAL activity
    var writerDb: OpaquePointer?
    sqlite3_open(sp, &writerDb)
    for tick in 0..<10 {
        if let wdb = writerDb {
            var stmt: OpaquePointer?
            sqlite3_prepare_v2(wdb, "INSERT INTO steps (idx, step_type, status, permissions, step_payload) VALUES (?, 132, 2, NULL, ?);", -1, &stmt, nil)
            sqlite3_bind_int(stmt, 1, Int32(tick + 1))
            let payload = Data("call_\(tick + 1) run_command tick".utf8)
            _ = payload.withUnsafeBytes { rawPtr in
                sqlite3_bind_blob(stmt, 2, rawPtr.baseAddress, Int32(rawPtr.count), unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            }
            sqlite3_step(stmt)
            sqlite3_finalize(stmt)
        }
        let live = mon.scan(now: baseNow.addingTimeInterval(Double(tick)))
        lastMood = live.mood
        lastCount = live.activeItems.count
        if live.isTransientFailure { failedTicks += 1 }
        if live.mood == .idle || live.activeItems.isEmpty { idleTicks += 1 }
    }
    if let wdb = writerDb { sqlite3_close(wdb) }
    check(failedTicks == 0 && idleTicks == 0,
          "8. 10-tick isolated WAL scan has 0 transient errors and 0 false-idle drops (mood=\(lastMood), active=\(lastCount))",
          "failedTicks=\(failedTicks) idleTicks=\(idleTicks)")
}

// Test 9: Weather WMO Code -> Skin Mapping
do {
    let sunny = WeatherSnapshot.mapSkin(wmoCode: 0, tempC: 24.0)
    let cloudy = WeatherSnapshot.mapSkin(wmoCode: 3, tempC: 18.0)
    let rainy = WeatherSnapshot.mapSkin(wmoCode: 61, tempC: 15.0)
    let snowy = WeatherSnapshot.mapSkin(wmoCode: 73, tempC: -2.0)
    let stormy = WeatherSnapshot.mapSkin(wmoCode: 95, tempC: 22.0)
    check(sunny.skin == .sunny && cloudy.skin == .cloudy && rainy.skin == .rainy && snowy.skin == .snowy && stormy.skin == .stormy,
          "9. WMO weather codes map accurately to all 5 skins",
          "got \(sunny.skin), \(cloudy.skin), \(rainy.skin), \(snowy.skin), \(stormy.skin)")
}

// Test 10: Cold temperature (<=2C) forces snowy skin, strong wind (>=38km/h) forces stormy skin
do {
    let coldClear = WeatherSnapshot.mapSkin(wmoCode: 0, tempC: 1.5, windKmh: 8.0)
    let windyCloudy = WeatherSnapshot.mapSkin(wmoCode: 2, tempC: 16.0, windKmh: 42.0)
    check(coldClear.skin == .snowy && windyCloudy.skin == .stormy,
          "10. Extreme cold (<=2°C) -> snowy and high wind (>=38km/h) -> stormy",
          "got cold=\(coldClear.skin) windy=\(windyCloudy.skin)")
}

// Test 11: 4-style random rotation pool (classic original + 3 3D bots), non-repeating draw & legacy recolor fallback to .auto
do {
    let specs = HourlyBotCatalog.all
    let ids = specs.map(\.hour)
    let allReady = ids == [0, 9, 13, 17] && specs.allSatisfy { HourlyBotCatalog.hasSprite(for: $0.hour) }
    let classicKept = HourlyBotMode(rawValue: "classic") == .fixed(0) && HourlyBotMode(rawValue: "hour_0") == .fixed(0)
    let legacyMigrated = ["hour_1", "hour_2", "hour_3", "hour_4"].allSatisfy {
        HourlyBotMode(rawValue: $0) == .auto
    }
    var prev = HourlyBotCatalog.randomReadySlot(excluding: nil)
    var visited: Set<Int> = [prev]
    var repeatedAdjacent = false
    for _ in 0..<50 {
        let next = HourlyBotCatalog.randomReadySlot(excluding: prev)
        if next == prev { repeatedAdjacent = true }
        visited.insert(next)
        prev = next
    }
    check(allReady && classicKept && legacyMigrated && HourlyBotCatalog.rotationIntervalSeconds == 600.0 && !repeatedAdjacent && visited.count == 4,
          "11. 4-style random pool (600s, classic + 3 3D) has all sprites ready, 0 consecutive repeats, and migrates removed recolors to .auto",
          "allReady=\(allReady) classicKept=\(classicKept) legacyMigrated=\(legacyMigrated) repeated=\(repeatedAdjacent) visited=\(visited)")
}

// Test 12: upload_files argument placed after >5KB script body still triggers Submit upload alert at 6s
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "root-up-large", title: "拼多多轮播图上传", status: "CASCADE_RUN_STATUS_IDLE", notIdle: 1, time: "2026-12-25T10:00:00Z")
    insertSummary(dir: dir, id: "sub-up-large", title: "", parentId: "root-up-large", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-25T10:01:00Z")
    let sp = createStepsTable(dir: dir, id: "sub-up-large")
    let longScript = String(repeating: "// inspect carousel dom node\n", count: 220) // >6,000 bytes
    let payload = "call_214 webview_browser {\"script\":\"\(longScript)\",\"upload_files\":[\"real_rack_square.jpg\"]}"
    insertStepBlob(dbPath: sp, idx: 214, stepType: 132, status: 2, payloadText: payload)
    setFileMtime(path: sp, date: baseNow.addingTimeInterval(-6))
    let res = AntigravityMonitor(antigravityDir: dir).scan(now: baseNow)
    check(res.mood == .waitingAuth(headline: "📤 等你点 Submit 传文件", title: "拼多多轮播图上传", extraCount: 0, conversationId: "root-up-large"),
          "12. upload_files past 4KB payload offset still triggers Submit upload alert",
          "got \(res.mood)")
}

// Test 13: Post-approval upload execution step (immediately following UPLOAD_NEEDS_PERMISSION approval) stays .working at 25s
do {
    let dir = makeMockDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    insertSummary(dir: dir, id: "root-up-approved", title: "抖店详情图上传", status: "CASCADE_RUN_STATUS_IDLE", notIdle: 1, time: "2026-12-25T10:05:00Z")
    insertSummary(dir: dir, id: "sub-up-approved", title: "", parentId: "root-up-approved", status: "CASCADE_RUN_STATUS_RUNNING", notIdle: 1, time: "2026-12-25T10:06:00Z")
    let sp = createStepsTable(dir: dir, id: "sub-up-approved")
    let priorApprovedPayload = "call_406 webview_browser {\"script\":\"await input.setInputFiles(['pro_detail_1.jpg'])\"} "
        + String(repeating: " ", count: 8000)
        + "{\"error\":{\"code\":\"UPLOAD_NEEDS_PERMISSION\",\"message\":\"The user approved uploading \\\"pro_detail_1.jpg\\\" to https://fxg.jinritemai.com for the next webview_browser step.\"}}"
    insertStepBlob(dbPath: sp, idx: 407, stepType: 132, status: 3, payloadText: priorApprovedPayload)
    insertStepBlob(dbPath: sp, idx: 408, stepType: 15, status: 3, payloadText: "planner follow-up")
    insertStepBlob(dbPath: sp, idx: 409, stepType: 132, status: 2, payloadText: "call_409 webview_browser {\"script\":\"await input.setInputFiles(['pro_detail_1.jpg'])\"}")
    setFileMtime(path: sp, date: baseNow.addingTimeInterval(-25))
    let res = AntigravityMonitor(antigravityDir: dir).scan(now: baseNow)
    check(res.mood == .working(title: "抖店详情图上传", count: 1),
          "13. Post-approval upload execution step (25s) stays .working without duplicate Submit alert",
          "got \(res.mood)")
}

print("=== Summary: \(passed) passed, \(failed) failed ===")
exit(failed == 0 ? 0 : 1)
