import Foundation
import AppKit
import Combine
import SwiftUI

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
            defaults.set(showWorkingBubble, forKey: "showWorkingBubble")
            refreshDisplayMood()
        }
    }
    @Published public var showCompletedBubble: Bool {
        didSet {
            defaults.set(showCompletedBubble, forKey: "showCompletedBubble")
            refreshDisplayMood()
        }
    }
    @Published public var petScale: Double {
        didSet {
            defaults.set(petScale, forKey: "petScale")
            onScaleChanged?(petScale)
        }
    }
    @Published public var isHovering: Bool = false
    @Published public var hopOffset: CGFloat = 0
    @Published public var floatPhase: Double = 0

    public var idleImage: NSImage?
    public var alertImage: NSImage?
    public var onScaleChanged: ((Double) -> Void)?

    private var liveMood: PetMood = .idle
    private var previousWaitingIds: Set<String> = []
    private var previousRunningById: [String: String] = [:]
    private var demoMoodOverride: PetMood?
    private var completedMoodOverride: PetMood?
    private var pollTimer: Timer?
    private var animTimer: Timer?
    private var demoWorkItem: DispatchWorkItem?
    private var completedWorkItem: DispatchWorkItem?

    public init() {
        self.soundEnabled = defaults.object(forKey: "soundEnabled") as? Bool ?? true
        self.showWorkingBubble = defaults.object(forKey: "showWorkingBubble") as? Bool ?? false
        self.showCompletedBubble = defaults.object(forKey: "showCompletedBubble") as? Bool ?? true
        let savedScale = defaults.double(forKey: "petScale")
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
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.performScan()
            }
        }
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
        self.activeItems = result.activeItems
        self.liveMood = result.mood

        // Detect newly waiting authorization conversations
        let currentWaitingIds = Set(result.activeItems.filter { $0.isWaitingAuth }.map { $0.id })
        let newlyWaiting = currentWaitingIds.subtracting(previousWaitingIds)
        previousWaitingIds = currentWaitingIds

        if !newlyWaiting.isEmpty {
            playAlertChime()
            triggerHop()
        }

        // Detect running -> idle completion celebration
        let currentRunningById = Dictionary(
            uniqueKeysWithValues: result.activeItems.filter { $0.isRunning }.map { ($0.id, $0.title) }
        )
        if demoMoodOverride == nil && currentWaitingIds.isEmpty {
            let finished = previousRunningById.keys.filter { currentRunningById[$0] == nil }
            if let doneId = finished.first, let doneTitle = previousRunningById[doneId], showCompletedBubble {
                showTemporaryCompletion(title: doneTitle)
            }
        }
        previousRunningById = currentRunningById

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
        triggerHop()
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
            return "🤖"
        case .completed:
            return "🤖✓"
        case .idle:
            return "🤖"
        }
    }

    private func startAnimationTimer() {
        animTimer?.invalidate()
        animTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                let speed = self.displayMood.isWaitingAuth ? 0.22 : 0.08
                self.floatPhase += speed
                if self.floatPhase > .pi * 200 {
                    self.floatPhase = 0
                }
            }
        }
    }

    public func shutdown() {
        pollTimer?.invalidate()
        animTimer?.invalidate()
        demoWorkItem?.cancel()
        completedWorkItem?.cancel()
    }
}
