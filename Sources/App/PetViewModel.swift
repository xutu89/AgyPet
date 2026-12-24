import Foundation
import AppKit
import Combine
import SwiftUI
import UserNotifications

@MainActor
public final class PetViewModel: ObservableObject {
    private let monitor = AntigravityMonitor()
    private let presets = PresetLibrary()
    private let defaults = UserDefaults.standard
    private let pollQueue = DispatchQueue(label: "com.agypet.monitor", qos: .utility)

    @Published public var isAntigravityDetected: Bool = false
    @Published public var displayMood: PetMood = .idle
    @Published public var activeItems: [ConversationStatusItem] = []
    @Published public var soundEnabled: Bool {
        didSet { defaults.set(soundEnabled, forKey: "soundEnabled") }
    }
    @Published public var notificationsEnabled: Bool {
        didSet {
            defaults.set(notificationsEnabled, forKey: "notificationsEnabled")
            if notificationsEnabled {
                requestNotificationPermission()
            }
        }
    }
    @Published public var snoozedUntil: Date? = nil
    @Published public var showWorkingBubble: Bool {
        didSet {
            defaults.set(showWorkingBubble, forKey: "showWorkingBubble_v2")
            refreshDisplayMood()
        }
    }
    @Published public var showCompletedBubble: Bool {
        didSet {
            defaults.set(showCompletedBubble, forKey: "showCompletedBubble_v2")
            refreshDisplayMood()
        }
    }
    @Published public var proactiveFrequency: ProactiveFrequency {
        didSet {
            defaults.set(proactiveFrequency.rawValue, forKey: "proactiveFreq")
            if proactiveFrequency == .quiet {
                chatMessage = nil
                chatWorkItem?.cancel()
            } else {
                nextCareCountdown = Double.random(in: proactiveFrequency.bubbleIntervalRange)
            }
        }
    }
    @Published public var petScale: Double {
        didSet {
            defaults.set(petScale, forKey: "petScale_v2")
            onScaleChanged?(petScale)
        }
    }
    @Published public var skinSelectionRaw: String {
        didSet {
            defaults.set(skinSelectionRaw, forKey: "weatherSkinMode")
        }
    }
    @Published public var hourlyBotModeRaw: String {
        didSet {
            defaults.set(hourlyBotModeRaw, forKey: "hourlyBotMode")
        }
    }
    @Published public var activeHourlyHour: Int = HourlyBotCatalog.classicSlot
    private var loadedHourlyBotHour: Int? = nil
    private var loadedHourlyBotImage: NSImage? = nil
    private var loadedClassicPair: WeatherSkinRenderer.SkinPair? = nil
    private var lazyCompletedWave: NSImage? = nil
    private var botRotateCountdown: Double = HourlyBotCatalog.rotationIntervalSeconds
    @Published public var activeWeatherSkin: WeatherSkin = .cloudy
    @Published public var latestWeather: WeatherSnapshot? = nil
    @Published public var isHovering: Bool = false
    @Published public var hopOffset: CGFloat = 0
    @Published public var floatPhase: Double = 0
    @Published public var activeTrick: RobotTrick = .none
    @Published public var trickProgress: Double = 0
    @Published public var chatMessage: String? = nil

    public var idleImage: NSImage?
    public var alertImage: NSImage?
    public var onScaleChanged: ((Double) -> Void)?

    public var activeHourlySprite: NSImage? {
        return loadedHourlyBotImage
    }

    public var currentIdleSprite: NSImage? {
        loadedClassicPair?.idle ?? idleImage
    }

    public var currentWaveSprite: NSImage? {
        loadedClassicPair?.wave ?? idleImage
    }

    public var urgentAlertSprite: NSImage? {
        alertImage ?? idleImage
    }

    public var completedWaveSprite: NSImage? {
        if lazyCompletedWave == nil, let alert = alertImage {
            lazyCompletedWave = WeatherSkinRenderer.renderCompletedWave(alertBase: alert)
        }
        return lazyCompletedWave ?? currentWaveSprite
    }

    private var liveMood: PetMood = .idle
    private var previousWaitingIds: Set<String> = []
    private var everConfirmedRunning: [String: String] = [:]
    private var missingTicksCount: [String: Int] = [:]
    private var demoMoodOverride: PetMood?
    private var completedMoodOverride: PetMood?
    private var pollTimer: Timer?
    private var animTimer: Timer?
    private var animTimerInterval: TimeInterval = 0
    private var pollTimerInterval: TimeInterval = 0
    private var weatherTimer: Timer?
    private var demoWorkItem: DispatchWorkItem?
    private var completedWorkItem: DispatchWorkItem?
    private var chatWorkItem: DispatchWorkItem?
    private var dismissedAlertIds: Set<String> = []
    private var lastAlertSoundTime: Date = .distantPast
    private var animTickCounter: Int = 0
    private var isScreenAsleep: Bool = false
    private var sleepObservers: [NSObjectProtocol] = []

    private var trickElapsed: Double = 0
    private var trickDuration: Double = 1.0
    private var nextTrickCountdown: Double = 300.0
    private var nextCareCountdown: Double = 300.0
    private var idleDuration: Double = 0
    private var recentClickTimestamps: [Date] = []

    public init() {
        self.soundEnabled = defaults.object(forKey: "soundEnabled") as? Bool ?? true
        self.notificationsEnabled = defaults.object(forKey: "notificationsEnabled") as? Bool ?? false
        self.showWorkingBubble = defaults.object(forKey: "showWorkingBubble_v2") as? Bool ?? true
        self.showCompletedBubble = defaults.object(forKey: "showCompletedBubble_v2") as? Bool ?? true
        let freqRaw = defaults.string(forKey: "proactiveFreq") ?? ProactiveFrequency.lively.rawValue
        self.proactiveFrequency = ProactiveFrequency(rawValue: freqRaw) ?? .lively
        let savedScale = defaults.double(forKey: "petScale_v2")
        self.petScale = savedScale > 0.5 ? savedScale : 1.0
        let savedSkinMode = defaults.string(forKey: "weatherSkinMode") ?? "auto"
        self.skinSelectionRaw = savedSkinMode
        if case .fixed(let lockedSkin) = SkinSelectionMode(rawValue: savedSkinMode) {
            self.activeWeatherSkin = lockedSkin
        }
        let savedBotMode = defaults.string(forKey: "hourlyBotMode") ?? HourlyBotMode.auto.rawValue
        self.hourlyBotModeRaw = savedBotMode

        self.idleImage = Self.loadBundledImage(named: "pet_idle")
        self.alertImage = Self.loadBundledImage(named: "pet_alert")
        let initialBotMode = HourlyBotMode(rawValue: savedBotMode)
        switch initialBotMode {
        case .auto:
            self.botRotateCountdown = HourlyBotCatalog.rotationIntervalSeconds
            let startSlot = HourlyBotCatalog.randomReadySlot(excluding: nil)
            self.applyBotSlot(startSlot, announce: false, userInitiated: false)
        case .fixed(let slot):
            self.applyBotSlot(slot, announce: false, userInitiated: false)
        }

        if self.notificationsEnabled {
            requestNotificationPermission()
        }
        registerSleepObservers()
        startMonitoring()
        startAnimationTimer()

        // Lively entrance flip + warm time-aware greeting immediately on launch
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self, !self.displayMood.isWaitingAuth else { return }
            let (_, msg) = self.presets.nextTimeGreeting()
            self.triggerTrick(.backflip)
            if self.proactiveFrequency != .quiet {
                self.showChatBubble(msg, duration: 5.2)
            }
        }
    }

    private static func loadBundledImage(named name: String) -> NSImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        let devPath = FileManager.default.currentDirectoryPath + "/Resources/\(name).png"
        return NSImage(contentsOfFile: devPath)
    }

    public func setHourlyBotMode(_ mode: HourlyBotMode) {
        hourlyBotModeRaw = mode.rawValue
        switch mode {
        case .auto:
            botRotateCountdown = HourlyBotCatalog.rotationIntervalSeconds
            let next = HourlyBotCatalog.randomReadySlot(excluding: loadedHourlyBotHour)
            applyBotSlot(next, announce: true, userInitiated: true)
        case .fixed(let slot):
            if !HourlyBotCatalog.hasSprite(for: slot) {
                showChatBubble("该造型资源缺失，暂时回退原版显示", duration: 4.0)
                applyBotSlot(HourlyBotCatalog.classicSlot, announce: false, userInitiated: true)
                return
            }
            applyBotSlot(slot, announce: true, userInitiated: true)
        }
    }

    public func randomizeBotNow() {
        hourlyBotModeRaw = HourlyBotMode.auto.rawValue
        botRotateCountdown = HourlyBotCatalog.rotationIntervalSeconds
        let next = HourlyBotCatalog.randomReadySlot(excluding: loadedHourlyBotHour)
        applyBotSlot(next, announce: false, userInitiated: true)
        if !displayMood.isWaitingAuth {
            triggerTrick(.spin360)
            if let spec = HourlyBotCatalog.spec(for: next) {
                showChatBubble("🎲 随机登场：\(spec.emoji) \(spec.name)（\(spec.styleLabel)）", duration: 4.0)
            }
        }
    }

    /// Keeps at most 1 active style decoded in memory (either 1 3D PNG or 1 anodized classic pair).
    private func applyBotSlot(_ slot: Int, announce: Bool, userInitiated: Bool) {
        let spec = HourlyBotCatalog.spec(for: slot) ?? HourlyBotCatalog.all.first!
        let alreadyLoaded = (loadedHourlyBotHour == spec.hour) &&
            (spec.isClassicSeries ? (loadedClassicPair != nil || idleImage == nil) : (loadedHourlyBotImage != nil))
        if !alreadyLoaded {
            activeHourlyHour = spec.hour
            loadedHourlyBotHour = spec.hour
            activeWeatherSkin = spec.auraSkin
            // Release previous style bitmaps immediately before loading the new one
            loadedHourlyBotImage = nil
            loadedClassicPair = nil
            if let classicSkin = spec.classicSkin, let idle = idleImage, let alert = alertImage {
                loadedClassicPair = WeatherSkinRenderer.renderSingleSkin(classicSkin, idleBase: idle, alertBase: alert)
            } else {
                loadedHourlyBotImage = HourlyBotCatalog.loadSprite(for: spec.hour)
            }
            objectWillChange.send()
        }
        if announce, (userInitiated || proactiveFrequency != .quiet) {
            let prefix = HourlyBotMode(rawValue: hourlyBotModeRaw) == .auto ? "🎲 随机换装" : "🎭 已锁定"
            showChatBubble("\(prefix)：\(spec.emoji) \(spec.name)（\(spec.styleLabel)）", duration: 3.8)
        }
    }

    public func startMonitoring() {
        performScan()
        schedulePollTimer(interval: 1.5)
    }

    private func schedulePollTimer(interval: TimeInterval) {
        if pollTimer != nil && abs(pollTimerInterval - interval) < 0.05 { return }
        pollTimer?.invalidate()
        pollTimerInterval = interval
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.performScan()
            }
        }
        timer.tolerance = interval * 0.2
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    public var isSnoozed: Bool {
        guard let until = snoozedUntil else { return false }
        return until > Date()
    }

    public func snoozeAlerts(minutes: Int) {
        if minutes <= 0 {
            snoozedUntil = nil
            showChatBubble("🔔 已恢复提醒监听", duration: 3.5)
        } else {
            snoozedUntil = Date().addingTimeInterval(TimeInterval(minutes * 60))
            refreshDisplayMood()
            showChatBubble("🔕 已暂停提醒 \(minutes) 分钟，到期自动恢复", duration: 4.0)
        }
    }

    public func dismissCurrentAlert() {
        if case .waitingAuth(_, _, _, let convId) = liveMood {
            dismissedAlertIds.insert(convId)
        }
        demoWorkItem?.cancel()
        demoMoodOverride = nil
        refreshDisplayMood()
        showChatBubble("👌 已忽略当前提醒，有新卡点再叫你", duration: 3.5)
    }

    public var hasVisibleBubble: Bool {
        switch displayMood {
        case .waitingAuth:
            return true
        case .completed:
            return showCompletedBubble
        case .working:
            return chatMessage != nil || showWorkingBubble || isHovering
        case .idle:
            return chatMessage != nil || isHovering
        }
    }

    /// Returns true only when the point (in bottom-up panel coordinates) hits the robot body or an active speech bubble,
    /// allowing clicks in transparent padding around the pet to pass through to underlying windows.
    public func isPointInInteractiveRegion(_ localPoint: NSPoint, panelSize: NSSize) -> Bool {
        let scale = CGFloat(petScale)
        let robotW = 176 * scale
        let robotH = 168 * scale
        let robotRect = NSRect(
            x: (panelSize.width - robotW) / 2,
            y: 0,
            width: robotW,
            height: robotH
        )
        if robotRect.contains(localPoint) {
            return true
        }
        if hasVisibleBubble {
            let bubbleW = 224 * scale
            let bubbleH = 68 * scale
            let bubbleRect = NSRect(
                x: (panelSize.width - bubbleW) / 2,
                y: panelSize.height - bubbleH - 4 * scale,
                width: bubbleW,
                height: bubbleH
            )
            if bubbleRect.contains(localPoint) {
                return true
            }
        }
        return false
    }

    private func registerSleepObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        let sleepObs = nc.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isScreenAsleep = true
                self?.updateAnimationTimerCadence()
            }
        }
        let wakeObs = nc.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isScreenAsleep = false
                self?.updateAnimationTimerCadence()
                self?.performScan()
            }
        }
        sleepObservers = [sleepObs, wakeObs]
    }

    private func requestNotificationPermission() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func postSystemNotification(headline: String, title: String) {
        guard notificationsEnabled else { return }
        let content = UNMutableNotificationContent()
        content.title = headline
        content.body = "对话：\(PetMood.truncate(title, maxChars: 40))"
        content.sound = nil
        let req = UNNotificationRequest(identifier: "agypet-alert-\(UUID().uuidString)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req) { _ in }
    }

    private func performScan() {
        guard !isScreenAsleep else { return }
        let mon = monitor
        pollQueue.async { [weak self] in
            let result = mon.scan()
            Task { @MainActor in
                self?.applyScanResult(result)
            }
        }
    }

    private func applyScanResult(_ result: ScanResult) {
        guard !result.isTransientFailure else { return }

        self.activeItems = result.activeItems
        self.liveMood = result.mood

        if let until = snoozedUntil, until <= Date() {
            snoozedUntil = nil
        }

        let currentWaitingIds = Set(result.activeItems.filter { $0.isWaitingAuth }.map { $0.id })
        // Forget dismissed IDs once they are no longer waiting so a future gate alerts normally
        dismissedAlertIds = dismissedAlertIds.intersection(currentWaitingIds)
        let newlyWaiting = currentWaitingIds.subtracting(previousWaitingIds).subtracting(dismissedAlertIds)
        previousWaitingIds = currentWaitingIds

        if !newlyWaiting.isEmpty && !isSnoozed {
            activeTrick = .none
            trickProgress = 0
            chatMessage = nil
            chatWorkItem?.cancel()
            playAlertChime()
            if case .waitingAuth(let headline, let title, _, _) = result.mood {
                postSystemNotification(headline: headline, title: title)
            }
            triggerHop()
        }

        let currentRunningById = Dictionary(
            uniqueKeysWithValues: result.activeItems.filter { $0.isRunning }.map { ($0.id, $0.title) }
        )
        for (id, title) in currentRunningById {
            everConfirmedRunning[id] = title
            missingTicksCount[id] = 0
        }

        let trackedIds = Array(everConfirmedRunning.keys)
        for id in trackedIds where currentRunningById[id] == nil {
            let nextMiss = (missingTicksCount[id] ?? 0) + 1
            missingTicksCount[id] = nextMiss
            if nextMiss >= 5 {
                let doneTitle = everConfirmedRunning.removeValue(forKey: id) ?? "任务"
                missingTicksCount.removeValue(forKey: id)
                if demoMoodOverride == nil && currentWaitingIds.isEmpty && showCompletedBubble {
                    showTemporaryCompletion(title: doneTitle)
                }
            }
        }

        let detected = monitor.hasDataStore
        if isAntigravityDetected != detected {
            isAntigravityDetected = detected
        }
        refreshDisplayMood()
        // Adaptive polling: 1.0s while active tasks exist, 2.5s when idle, 15.0s when Antigravity isn't installed
        let nextInterval: TimeInterval
        if !result.activeItems.isEmpty {
            nextInterval = 1.0
        } else if detected {
            nextInterval = 2.5
        } else {
            nextInterval = 15.0
        }
        schedulePollTimer(interval: nextInterval)
        updateAnimationTimerCadence()
    }

    private func refreshDisplayMood() {
        if let demo = demoMoodOverride {
            displayMood = demo
        } else if case .waitingAuth(_, _, _, let convId) = liveMood,
                  !isSnoozed,
                  !dismissedAlertIds.contains(convId) {
            displayMood = liveMood
        } else if let done = completedMoodOverride, showCompletedBubble {
            displayMood = done
        } else if case .waitingAuth = liveMood {
            // Current waiting alert is snoozed or dismissed; downgrade visual mood cleanly
            if let running = activeItems.first(where: { $0.isRunning }) {
                displayMood = .working(title: running.title, count: activeItems.count)
            } else {
                displayMood = .idle
            }
        } else {
            displayMood = liveMood
        }
    }

    private func showTemporaryCompletion(title: String) {
        completedWorkItem?.cancel()
        chatMessage = nil
        completedMoodOverride = .completed(title: title)
        triggerTrick(.cheerTripleHop)
        refreshDisplayMood()

        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.completedMoodOverride = nil
                self?.refreshDisplayMood()
            }
        }
        completedWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: item)
    }

    public func showChatBubble(_ message: String, duration: TimeInterval = 5.2) {
        guard !displayMood.isWaitingAuth else { return }
        chatWorkItem?.cancel()
        chatMessage = message
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.chatMessage = nil
            }
        }
        chatWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: item)
    }

    public func triggerDemoAlert(duration: TimeInterval = 4.5) {
        demoWorkItem?.cancel()
        activeTrick = .none
        trickProgress = 0
        chatMessage = nil
        demoMoodOverride = .waitingAuth(
            headline: "🔔 授权提醒测试",
            title: "点击气泡可直达反重力",
            extraCount: 0,
            conversationId: "demo"
        )
        refreshDisplayMood()
        playAlertChime()
        triggerHop()

        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.demoMoodOverride = nil
                self?.refreshDisplayMood()
            }
        }
        demoWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: item)
    }

    public func performSomersaultNow() {
        guard !displayMood.isWaitingAuth else { return }
        let choices: [(RobotTrick, String)] = [
            (.backflip, "🤸 反重力后空翻！陀螺仪零误差落地"),
            (.frontflip, "🌀 360° 战术前空翻，祝这把构建零报错"),
            (.doubleFlip, "🔥 超频 720° 二连翻！算力气场全开")
        ]
        let (flip, line) = choices.randomElement() ?? choices[0]
        triggerTrick(flip)
        showChatBubble(line, duration: 4.5)
    }

    public func greetUserNow() {
        guard !displayMood.isWaitingAuth else { return }
        let (trick, msg) = presets.nextGreetButton()
        triggerTrick(trick)
        showChatBubble(msg, duration: 5.2)
    }

    public func triggerPlayfulTrick() {
        guard !displayMood.isWaitingAuth else { return }
        let now = Date()
        recentClickTimestamps.append(now)
        recentClickTimestamps = recentClickTimestamps.filter { now.timeIntervalSince($0) <= 5.0 }
        let isCombo = recentClickTimestamps.count >= 3
        if isCombo {
            recentClickTimestamps.removeAll()
        }
        let (trick, msg) = presets.nextClickReaction(isCombo: isCombo)
        triggerTrick(trick)
        showChatBubble(msg, duration: 4.8)
    }

    public func triggerTrick(_ trick: RobotTrick) {
        activeTrick = trick
        trickElapsed = 0
        trickProgress = 0
        switch trick {
        case .backflip, .frontflip: trickDuration = 0.88
        case .doubleFlip: trickDuration = 1.05
        case .spin360: trickDuration = 0.92
        case .happyDance: trickDuration = 1.15
        case .cheerTripleHop: trickDuration = 1.08
        case .patrolGlide: trickDuration = 2.1
        case .happyWave: trickDuration = 1.5
        case .sendLove: trickDuration = 1.65
        case .peekAround: trickDuration = 1.9
        case .sleepyDoze: trickDuration = 3.2
        case .rocketLaunch: trickDuration = 1.35
        case .figureEight: trickDuration = 1.85
        case .jellySquish: trickDuration = 1.10
        case .dizzyWobble: trickDuration = 1.55
        case .bowSalute: trickDuration = 1.25
        case .tornadoSpin: trickDuration = 1.25
        case .shyPeek: trickDuration = 1.50
        case .confettiBurst: trickDuration = 1.35
        case .none: trickDuration = 0.1
        }
        nextTrickCountdown = Double.random(in: proactiveFrequency.stuntIntervalRange)
        updateAnimationTimerCadence()
    }

    public func triggerHop() {
        withAnimation(.spring(response: 0.22, dampingFraction: 0.45)) {
            hopOffset = -14
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            withAnimation(.spring(response: 0.32, dampingFraction: 0.55)) {
                self?.hopOffset = 0
            }
        }
    }

    public func playAlertChime() {
        guard soundEnabled else { return }
        let now = Date()
        // Cooldown prevents noisy rapid chimes when multiple subagents pause simultaneously
        guard now.timeIntervalSince(lastAlertSoundTime) >= 3.0 else { return }
        lastAlertSoundTime = now
        if let sound = NSSound(named: NSSound.Name("Glass")) {
            sound.stop()
            sound.play()
        } else {
            NSSound.beep()
        }
    }

    public func resolveAntigravityAppURL() -> URL? {
        let fm = FileManager.default
        let candidateURLs: [URL?] = [
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.antigravity"),
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Antigravity"),
            URL(fileURLWithPath: "/Applications/Antigravity.app"),
            URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications/Antigravity.app")
        ]
        return candidateURLs.compactMap({ $0 }).first(where: { fm.fileExists(atPath: $0.path) })
    }

    public func handleAlertClick() {
        if case .waitingAuth(_, _, _, let convId) = displayMood, convId == "demo" {
            demoWorkItem?.cancel()
            demoMoodOverride = nil
            refreshDisplayMood()
            if let appURL = resolveAntigravityAppURL() {
                let cfg = NSWorkspace.OpenConfiguration()
                cfg.activates = true
                NSWorkspace.shared.openApplication(at: appURL, configuration: cfg) { _, _ in }
            } else {
                triggerPlayfulTrick()
                showChatBubble("✨ 演示完毕！未安装 Antigravity 也能陪你摸鱼", duration: 4.0)
            }
            return
        }
        openAntigravity()
    }

    public func openAntigravity() {
        guard let appURL = resolveAntigravityAppURL() else {
            showChatBubble("未检测到 Antigravity.app，当前为独立陪伴模式", duration: 4.0)
            return
        }
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: cfg) { _, _ in }
    }

    public var menuBarTitle: String {
        switch displayMood {
        case .waitingAuth:
            return "🤖⏸"
        case .working:
            return "🤖⚡"
        case .completed:
            return "🤖✓"
        case .idle:
            return "🤖"
        }
    }

    private func startAnimationTimer() {
        updateAnimationTimerCadence()
    }

    /// Adaptive timer cadence:
    /// - Screen asleep: stopped completely (0 Hz)
    /// - Stunt or urgent alert: 24 Hz (smooth flips/flashes)
    /// - Resting idle/working: 1 Hz countdown tick with zero view redraws -> ~0.2-1% CPU
    private func updateAnimationTimerCadence() {
        if isScreenAsleep {
            animTimer?.invalidate()
            animTimer = nil
            animTimerInterval = 0
            return
        }
        let targetInterval: TimeInterval = (activeTrick != .none || displayMood.isWaitingAuth)
            ? (1.0 / 30.0)
            : 1.0
        if animTimer != nil && abs(animTimerInterval - targetInterval) < 0.005 {
            return
        }
        animTimer?.invalidate()
        animTimerInterval = targetInterval
        let timer = Timer(timeInterval: targetInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self, !self.isScreenAsleep else { return }
                let stepDt = self.animTimerInterval
                let isHighFps = (self.activeTrick != .none || self.displayMood.isWaitingAuth)
                if isHighFps {
                    let speed = self.displayMood.isWaitingAuth ? 0.20 : 0.09
                    self.floatPhase += speed
                    if self.floatPhase > .pi * 400 {
                        self.floatPhase = 0
                    }
                }

                // 10-minute random 4-bot rotation piggybacked on existing timer (0 extra timers, 0 resting redraws)
                if HourlyBotMode(rawValue: self.hourlyBotModeRaw) == .auto {
                    self.botRotateCountdown -= stepDt
                    if self.botRotateCountdown <= 0 && !self.displayMood.isWaitingAuth {
                        self.botRotateCountdown = HourlyBotCatalog.rotationIntervalSeconds
                        let next = HourlyBotCatalog.randomReadySlot(excluding: self.loadedHourlyBotHour)
                        self.applyBotSlot(next, announce: true, userInitiated: false)
                    }
                }

                if case .idle = self.displayMood {
                    self.idleDuration += stepDt
                } else {
                    self.idleDuration = 0
                }

                if self.activeTrick != .none {
                    self.trickElapsed += stepDt
                    let p = min(1.0, self.trickElapsed / max(0.05, self.trickDuration))
                    self.trickProgress = p
                    if p >= 1.0 {
                        self.activeTrick = .none
                        self.trickProgress = 0
                        self.updateAnimationTimerCadence()
                    }
                } else if !self.displayMood.isWaitingAuth {
                    if self.proactiveFrequency != .quiet && self.chatMessage == nil {
                        self.nextCareCountdown -= stepDt
                        if self.nextCareCountdown <= 0 {
                            let isWorking: Bool
                            if case .working = self.displayMood { isWorking = true } else { isWorking = false }
                            let (trick, msg) = self.presets.nextProactiveAuto(isWorking: isWorking, weatherSkin: nil)
                            self.triggerTrick(trick)
                            self.showChatBubble(msg, duration: 5.2)
                            self.nextCareCountdown = Double.random(in: self.proactiveFrequency.bubbleIntervalRange)
                            return
                        }
                    }

                    self.nextTrickCountdown -= stepDt
                    if self.nextTrickCountdown <= 0 {
                        var pool: [RobotTrick] = [
                            .backflip, .frontflip, .doubleFlip,
                            .happyWave, .happyDance, .cheerTripleHop,
                            .patrolGlide, .spin360, .peekAround, .sendLove
                        ]
                        if self.idleDuration > 45.0 {
                            pool.append(.sleepyDoze)
                        }
                        self.triggerTrick(pool.randomElement() ?? .backflip)
                    }
                }
            }
        }
        timer.tolerance = targetInterval * 0.2
        RunLoop.main.add(timer, forMode: .common)
        animTimer = timer
    }

    public func shutdown() {
        let nc = NSWorkspace.shared.notificationCenter
        for obs in sleepObservers {
            nc.removeObserver(obs)
        }
        sleepObservers.removeAll()
        pollTimer?.invalidate()
        animTimer?.invalidate()
        weatherTimer?.invalidate()
        demoWorkItem?.cancel()
        completedWorkItem?.cancel()
        chatWorkItem?.cancel()
    }
}
