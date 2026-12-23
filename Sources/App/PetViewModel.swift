import Foundation
import AppKit
import Combine
import SwiftUI

public enum RobotTrick: Equatable, Sendable {
    case none
    case backflip
    case frontflip
    case happyWave
    case happyDance
    case spin360
    case peekAround
    case sendLove
    case sleepyDoze
}

private enum GreetingBank {
    static func timeBasedGreeting(date: Date = Date()) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        let pool: [String]
        switch hour {
        case 5..<9:
            pool = ["☀️ 早安呀！新的一天陪你一起冲～", "🌅 早呀！今天精神满满，随时待命！"]
        case 9..<12:
            pool = ["👋 嗨～上午好！放心干活，我帮你盯梢", "✨ 状态拉满！难题都会迎刃而解的～"]
        case 12..<14:
            pool = ["🍱 到饭点啦！代码放一放，先去好好干饭～", "🥢 午休时间！吃饱喝足下午才有精神呀"]
        case 14..<18:
            pool = ["☕ 下午好呀～盯屏幕久了记得喝口水歇歇眼", "💪 下午场加油！累了就伸个大大的懒腰～"]
        case 18..<22:
            pool = ["🌆 忙碌一天辛苦啦！你今天已经超棒了✨", "🍲 晚饭吃了吗？别光顾着忙忘了照顾自己呀"]
        default:
            pool = ["🌙 夜深啦，搞完这波就早点休息，别熬太晚哦", "⭐ 这么晚还在拼呀，抱抱你，注意护眼哦～"]
        }
        return pool.randomElement() ?? pool[0]
    }

    static let clickResponses: [(RobotTrick, String)] = [
        (.backflip, "🤸 嘿咻！给你表演个无重力后空翻～"),
        (.frontflip, "🌀 空中转体 360 度！稳稳落地，满分吧？"),
        (.happyWave, "👋 我在呢我在呢！随时听候老板差遣～"),
        (.sendLove, "💖 摸摸头充能 100%！今天也最喜欢你啦"),
        (.happyDance, "🎵 蹦擦擦～祝你今天零 Bug、一把过！"),
        (.peekAround, "👀 偷偷看你一眼，认真的样子超酷的！"),
        (.backflip, "🚀 别焦虑慢慢来，天大的事我陪你一起扛～"),
        (.sendLove, "🍵 坐了好久啦，快喝口水活动下脖子吧！"),
        (.happyWave, "😎 放心去摸鱼歇会儿，反重力卡住我肯定喊你"),
        (.frontflip, "🌟 今天也是闪闪发光的一天，为你打 Call！")
    ]

    static let proactiveCareLines: [(RobotTrick, String)] = [
        (.happyWave, "👋 悄悄挥挥手～需要我翻个跟头解闷吗？"),
        (.sendLove, "💗 辛苦啦！别忘了眨眨眼、放松下肩膀～"),
        (.happyDance, "🎶 哼着小曲陪你搬砖，今天效率超高呀！"),
        (.peekAround, "👀 正在帮你紧盯反重力，稳稳的别担心"),
        (.backflip, "🤸 久坐提神时间！看我原地翻个跟头～"),
        (.sendLove, "☕ 喝口温水润润喉，你真的很棒呢✨")
    ]
}

@MainActor
public final class PetViewModel: ObservableObject {
    private let monitor = AntigravityMonitor()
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
    @Published public var emotionalChatEnabled: Bool {
        didSet {
            defaults.set(emotionalChatEnabled, forKey: "emotionalChatEnabled")
            if !emotionalChatEnabled {
                chatMessage = nil
                chatWorkItem?.cancel()
            }
        }
    }
    @Published public var petScale: Double {
        didSet {
            defaults.set(petScale, forKey: "petScale_v2")
            onScaleChanged?(petScale)
        }
    }
    @Published public var isHovering: Bool = false
    @Published public var hopOffset: CGFloat = 0
    @Published public var floatPhase: Double = 0
    @Published public var activeTrick: RobotTrick = .none
    @Published public var trickProgress: Double = 0
    @Published public var chatMessage: String? = nil

    public var idleImage: NSImage?
    public var alertImage: NSImage?
    public var onScaleChanged: ((Double) -> Void)?

    private var liveMood: PetMood = .idle
    private var previousWaitingIds: Set<String> = []
    private var everConfirmedRunning: [String: String] = [:]
    private var missingTicksCount: [String: Int] = [:]
    private var demoMoodOverride: PetMood?
    private var completedMoodOverride: PetMood?
    private var pollTimer: Timer?
    private var animTimer: Timer?
    private var demoWorkItem: DispatchWorkItem?
    private var completedWorkItem: DispatchWorkItem?
    private var chatWorkItem: DispatchWorkItem?

    private var trickElapsed: Double = 0
    private var trickDuration: Double = 1.0
    private var nextTrickCountdown: Double = 6.5
    private var nextCareCountdown: Double = Double.random(in: 75.0...110.0)
    private var sessionFocusSeconds: Double = 0
    private var didSendSitReminder = false
    private var idleDuration: Double = 0

    private var clickDeck: [(RobotTrick, String)] = []
    private var careDeck: [(RobotTrick, String)] = []

    public init() {
        self.soundEnabled = defaults.object(forKey: "soundEnabled") as? Bool ?? true
        self.showWorkingBubble = defaults.object(forKey: "showWorkingBubble_v2") as? Bool ?? true
        self.showCompletedBubble = defaults.object(forKey: "showCompletedBubble_v2") as? Bool ?? true
        self.emotionalChatEnabled = defaults.object(forKey: "emotionalChatEnabled") as? Bool ?? true
        let savedScale = defaults.double(forKey: "petScale_v2")
        self.petScale = savedScale > 0.5 ? savedScale : 1.0

        self.idleImage = Self.loadBundledImage(named: "pet_idle")
        self.alertImage = Self.loadBundledImage(named: "pet_alert")

        startMonitoring()
        startAnimationTimer()

        // Warm time-aware greeting + lively entrance flip/wave on launch
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self = self, !self.displayMood.isWaitingAuth else { return }
            self.triggerTrick(.backflip)
            if self.emotionalChatEnabled {
                self.showChatBubble(GreetingBank.timeBasedGreeting(), duration: 5.0)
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
        triggerTrick(.happyDance)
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

    public func showChatBubble(_ message: String, duration: TimeInterval = 4.6) {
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
        let flip: RobotTrick = Bool.random() ? .backflip : .frontflip
        triggerTrick(flip)
        let line = flip == .backflip
            ? "🤸 嘿咻！给你来个空中后空翻～"
            : "🌀 前空翻 360° 稳稳落地！鼓掌👏"
        showChatBubble(line, duration: 4.2)
    }

    public func greetUserNow() {
        guard !displayMood.isWaitingAuth else { return }
        let trick: RobotTrick = Bool.random() ? .happyWave : .sendLove
        triggerTrick(trick)
        let msg = Bool.random() ? GreetingBank.timeBasedGreeting() : nextCareLine().1
        showChatBubble(msg, duration: 5.0)
    }

    public func triggerPlayfulTrick() {
        guard !displayMood.isWaitingAuth else { return }
        if clickDeck.isEmpty {
            clickDeck = GreetingBank.clickResponses.shuffled()
        }
        let (trick, msg) = clickDeck.removeFirst()
        triggerTrick(trick)
        showChatBubble(msg, duration: 4.5)
    }

    private func nextCareLine() -> (RobotTrick, String) {
        if careDeck.isEmpty {
            careDeck = GreetingBank.proactiveCareLines.shuffled()
        }
        return careDeck.removeFirst()
    }

    public func triggerTrick(_ trick: RobotTrick) {
        activeTrick = trick
        trickElapsed = 0
        trickProgress = 0
        switch trick {
        case .backflip, .frontflip: trickDuration = 0.88
        case .spin360: trickDuration = 0.92
        case .happyDance: trickDuration = 1.15
        case .happyWave: trickDuration = 1.5
        case .sendLove: trickDuration = 1.65
        case .peekAround: trickDuration = 1.9
        case .sleepyDoze: trickDuration = 3.2
        case .none: trickDuration = 0.1
        }
        nextTrickCountdown = Double.random(in: 7.0...11.0)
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
                let speed = self.displayMood.isWaitingAuth ? 0.16 : 0.068
                self.floatPhase += speed
                if self.floatPhase > .pi * 400 {
                    self.floatPhase = 0
                }

                self.sessionFocusSeconds += dt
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
                    // 45-minute sit/hydration care reminder
                    if self.emotionalChatEnabled && !self.didSendSitReminder && self.sessionFocusSeconds >= 2700 {
                        self.didSendSitReminder = true
                        self.triggerTrick(.happyWave)
                        self.showChatBubble("🧘 已经连续专注 45 分钟啦，起身走两步喝口水吧～", duration: 6.0)
                        self.nextCareCountdown = Double.random(in: 95.0...130.0)
                        return
                    }

                    // Proactive warm check-in bubble every ~75-110s
                    if self.emotionalChatEnabled {
                        self.nextCareCountdown -= dt
                        if self.nextCareCountdown <= 0 {
                            let (trick, msg) = self.nextCareLine()
                            self.triggerTrick(trick)
                            self.showChatBubble(msg, duration: 4.8)
                            self.nextCareCountdown = Double.random(in: 80.0...120.0)
                            return
                        }
                    }

                    // Autonomous playful stunt every ~7-11s
                    self.nextTrickCountdown -= dt
                    if self.nextTrickCountdown <= 0 {
                        var pool: [RobotTrick] = [.backflip, .frontflip, .happyWave, .happyDance, .spin360, .peekAround, .sendLove]
                        if self.idleDuration > 35.0 {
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
        demoWorkItem?.cancel()
        completedWorkItem?.cancel()
        chatWorkItem?.cancel()
    }
}
