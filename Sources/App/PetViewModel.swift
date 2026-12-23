import Foundation
import AppKit
import Combine
import SwiftUI

@MainActor
public final class PetViewModel: ObservableObject {
    private let monitor = AntigravityMonitor()
    private let weatherService = WeatherService()
    private let presets = PresetLibrary()
    private let defaults = UserDefaults.standard
    private let pollQueue = DispatchQueue(label: "com.agypet.monitor", qos: .utility)

    @Published public var displayMood: PetMood = .idle
    @Published public var activeItems: [ConversationStatusItem] = []
    @Published public var soundEnabled: Bool {
        didSet { defaults.set(soundEnabled, forKey: "soundEnabled") }
    }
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
    private var skinRenderer: WeatherSkinRenderer?
    public var onScaleChanged: ((Double) -> Void)?

    public var currentIdleSprite: NSImage? {
        skinRenderer?.pairs[activeWeatherSkin]?.idle ?? idleImage
    }

    public var currentWaveSprite: NSImage? {
        skinRenderer?.pairs[activeWeatherSkin]?.wave ?? idleImage
    }

    public var urgentAlertSprite: NSImage? {
        skinRenderer?.urgentAlert ?? alertImage ?? idleImage
    }

    public var completedWaveSprite: NSImage? {
        skinRenderer?.completedWave ?? currentWaveSprite
    }

    private var liveMood: PetMood = .idle
    private var previousWaitingIds: Set<String> = []
    private var everConfirmedRunning: [String: String] = [:]
    private var missingTicksCount: [String: Int] = [:]
    private var demoMoodOverride: PetMood?
    private var completedMoodOverride: PetMood?
    private var pollTimer: Timer?
    private var animTimer: Timer?
    private var weatherTimer: Timer?
    private var demoWorkItem: DispatchWorkItem?
    private var completedWorkItem: DispatchWorkItem?
    private var chatWorkItem: DispatchWorkItem?

    private var trickElapsed: Double = 0
    private var trickDuration: Double = 1.0
    private var nextTrickCountdown: Double = 5.5
    private var nextCareCountdown: Double = 10.0
    private var idleDuration: Double = 0
    private var recentClickTimestamps: [Date] = []

    public init() {
        self.soundEnabled = defaults.object(forKey: "soundEnabled") as? Bool ?? true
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

        self.idleImage = Self.loadBundledImage(named: "pet_idle")
        self.alertImage = Self.loadBundledImage(named: "pet_alert")
        if let idle = self.idleImage, let alert = self.alertImage {
            self.skinRenderer = WeatherSkinRenderer(idleBase: idle, alertBase: alert)
        }

        startMonitoring()
        startAnimationTimer()
        startWeatherMonitoring()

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

    public func startWeatherMonitoring() {
        weatherTimer?.invalidate()
        if skinSelectionRaw == "auto" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                self?.refreshWeather(showFeedback: false)
            }
        }
        let timer = Timer(timeInterval: 1800.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self, self.skinSelectionRaw == "auto" else { return }
                self.refreshWeather(showFeedback: false)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        weatherTimer = timer
    }

    public func setSkinSelection(_ mode: SkinSelectionMode) {
        skinSelectionRaw = mode.rawValue
        switch mode {
        case .auto:
            refreshWeather(showFeedback: true)
        case .fixed(let skin):
            activeWeatherSkin = skin
            triggerTrick(.spin360)
            showChatBubble("\(skin.emoji) 已切换「\(skin.shortName)」皮肤（离线锁定）", duration: 4.5)
        }
    }

    public func refreshWeather(showFeedback: Bool) {
        let svc = weatherService
        Task { [weak self] in
            guard let snap = await svc.fetchLiveWeather() else {
                await MainActor.run {
                    if showFeedback {
                        self?.showChatBubble("📡 暂时没拉到实时天气，稍后再试", duration: 3.8)
                    }
                }
                return
            }
            await MainActor.run {
                guard let self = self else { return }
                let oldSkin = self.activeWeatherSkin
                self.latestWeather = snap
                if self.skinSelectionRaw == "auto" {
                    self.activeWeatherSkin = snap.skin
                    if showFeedback || oldSkin != snap.skin {
                        let tempInt = Int(snap.temperatureC.rounded())
                        self.triggerTrick(.spin360)
                        self.showChatBubble("\(snap.skin.emoji) \(snap.city) \(tempInt)°C \(snap.conditionText) · 已换「\(snap.skin.shortName)」", duration: 5.0)
                    }
                } else if showFeedback {
                    let tempInt = Int(snap.temperatureC.rounded())
                    self.showChatBubble("📍 实况 \(snap.city) \(tempInt)°C \(snap.conditionText)（当前手动锁定皮肤）", duration: 4.8)
                }
            }
        }
    }

    public func startMonitoring() {
        performScan()
        pollTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.performScan()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    private func performScan() {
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

        let currentWaitingIds = Set(result.activeItems.filter { $0.isWaitingAuth }.map { $0.id })
        let newlyWaiting = currentWaitingIds.subtracting(previousWaitingIds)
        previousWaitingIds = currentWaitingIds

        if !newlyWaiting.isEmpty {
            activeTrick = .none
            trickProgress = 0
            chatMessage = nil
            chatWorkItem?.cancel()
            playAlertChime()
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

        refreshDisplayMood()
    }

    private func refreshDisplayMood() {
        if let demo = demoMoodOverride {
            displayMood = demo
        } else if case .waitingAuth = liveMood {
            displayMood = liveMood
        } else if let done = completedMoodOverride, showCompletedBubble {
            displayMood = done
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
        case .none: trickDuration = 0.1
        }
        nextTrickCountdown = Double.random(in: proactiveFrequency.stuntIntervalRange)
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
        if let sound = NSSound(named: NSSound.Name("Glass")) {
            sound.stop()
            sound.play()
        } else {
            NSSound.beep()
        }
    }

    public func openAntigravity() {
        let appURL = URL(fileURLWithPath: "/Applications/Antigravity.app")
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
        animTimer?.invalidate()
        let dt = 1.0 / 30.0
        let timer = Timer(timeInterval: dt, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                let speed = self.displayMood.isWaitingAuth ? 0.16 : 0.072
                self.floatPhase += speed
                if self.floatPhase > .pi * 400 {
                    self.floatPhase = 0
                }

                if case .idle = self.displayMood {
                    self.idleDuration += dt
                } else {
                    self.idleDuration = 0
                }

                if self.activeTrick != .none {
                    self.trickElapsed += dt
                    let p = min(1.0, self.trickElapsed / max(0.05, self.trickDuration))
                    self.trickProgress = p
                    if p >= 1.0 {
                        self.activeTrick = .none
                        self.trickProgress = 0
                    }
                } else if !self.displayMood.isWaitingAuth {
                    // Proactive emotional value + matching stunt WITHOUT needing user clicks!
                    if self.proactiveFrequency != .quiet && self.chatMessage == nil {
                        self.nextCareCountdown -= dt
                        if self.nextCareCountdown <= 0 {
                            let isWorking: Bool
                            if case .working = self.displayMood { isWorking = true } else { isWorking = false }
                            let (trick, msg) = self.presets.nextProactiveAuto(isWorking: isWorking, weatherSkin: self.activeWeatherSkin)
                            self.triggerTrick(trick)
                            self.showChatBubble(msg, duration: 5.2)
                            self.nextCareCountdown = Double.random(in: self.proactiveFrequency.bubbleIntervalRange)
                            return
                        }
                    }

                    // Autonomous frequent playful stunt every 5.5-8.5s (lively default)
                    self.nextTrickCountdown -= dt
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
        RunLoop.main.add(timer, forMode: .common)
        animTimer = timer
    }

    public func shutdown() {
        pollTimer?.invalidate()
        animTimer?.invalidate()
        weatherTimer?.invalidate()
        demoWorkItem?.cancel()
        completedWorkItem?.cancel()
        chatWorkItem?.cancel()
    }
}
