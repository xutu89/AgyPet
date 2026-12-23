import Foundation
import AppKit
import Combine
import SwiftUI

public enum RobotTrick: Equatable, Sendable {
    case none
    case spin360
    case peekAround
    case boostJump
    case happyWave
    case sleepyDoze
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

    private var trickElapsed: Double = 0
    private var trickDuration: Double = 1.0
    private var nextTrickCountdown: Double = 6.0
    private var idleDuration: Double = 0

    public init() {
        self.soundEnabled = defaults.object(forKey: "soundEnabled") as? Bool ?? true
        self.showWorkingBubble = defaults.object(forKey: "showWorkingBubble_v2") as? Bool ?? true
        self.showCompletedBubble = defaults.object(forKey: "showCompletedBubble_v2") as? Bool ?? true
        let savedScale = defaults.double(forKey: "petScale_v2")
        self.petScale = savedScale > 0.5 ? savedScale : 1.0

        self.idleImage = Self.loadBundledImage(named: "pet_idle")
        self.alertImage = Self.loadBundledImage(named: "pet_alert")

        startMonitoring()
        startAnimationTimer()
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
        // Critical: Ignore transient SQLite/WAL contention so state never falsely drops to idle or completed
        guard !result.isTransientFailure else { return }

        self.activeItems = result.activeItems
        self.liveMood = result.mood

        // Detect newly waiting authorization conversations
        let currentWaitingIds = Set(result.activeItems.filter { $0.isWaitingAuth }.map { $0.id })
        let newlyWaiting = currentWaitingIds.subtracting(previousWaitingIds)
        previousWaitingIds = currentWaitingIds

        if !newlyWaiting.isEmpty {
            activeTrick = .none
            trickProgress = 0
            playAlertChime()
            triggerHop()
        }

        // Track confirmed running conversations with 5-second continuous-idle completion debounce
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
        completedMoodOverride = .completed(title: title)
        triggerTrick(.happyWave)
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

    public func triggerDemoAlert(duration: TimeInterval = 4.5) {
        demoWorkItem?.cancel()
        activeTrick = .none
        trickProgress = 0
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

    public func triggerPlayfulTrick() {
        guard !displayMood.isWaitingAuth else { return }
        let choices: [RobotTrick] = [.spin360, .boostJump, .happyWave, .peekAround]
        let pick = choices.randomElement() ?? .spin360
        triggerTrick(pick)
    }

    public func triggerTrick(_ trick: RobotTrick) {
        activeTrick = trick
        trickElapsed = 0
        trickProgress = 0
        switch trick {
        case .spin360: trickDuration = 0.95
        case .peekAround: trickDuration = 2.0
        case .boostJump: trickDuration = 0.85
        case .happyWave: trickDuration = 1.6
        case .sleepyDoze: trickDuration = 3.2
        case .none: trickDuration = 0.1
        }
        nextTrickCountdown = Double.random(in: 8.0...13.0)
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
                    self.nextTrickCountdown -= dt
                    if self.nextTrickCountdown <= 0 {
                        var pool: [RobotTrick] = [.spin360, .peekAround, .boostJump, .happyWave]
                        if self.idleDuration > 35.0 {
                            pool.append(.sleepyDoze)
                        }
                        self.triggerTrick(pool.randomElement() ?? .spin360)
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
    }
}
