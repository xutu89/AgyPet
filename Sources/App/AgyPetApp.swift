import AppKit
import SwiftUI
import Combine
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let viewModel = PetViewModel()
    private var panel: FloatingPetPanel?
    private var statusItem: NSStatusItem?
    private var cancellables: Set<AnyCancellable> = []

    private let posXKey = "petOriginX_v2"
    private let posYKey = "petOriginY_v2"

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure only one AgyPet instance can run even if launched from different paths
        if let bundleId = Bundle.main.bundleIdentifier {
            let currentPid = ProcessInfo.processInfo.processIdentifier
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId)
                .filter { $0.processIdentifier != currentPid }
            if !others.isEmpty {
                NSApp.terminate(nil)
                return
            }
        }

        NSApp.setActivationPolicy(.accessory)
        setupMenuBar()
        setupFloatingPanel()

        viewModel.onScaleChanged = { [weak self] newScale in
            self?.resizePanel(scale: newScale)
        }
    }

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = viewModel.menuBarTitle
        item.button?.action = #selector(statusItemClicked(_:))
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.target = self
        self.statusItem = item

        viewModel.$displayMood
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.statusItem?.button?.title = self?.viewModel.menuBarTitle ?? "🤖"
            }
            .store(in: &cancellables)
    }

    private func setupFloatingPanel() {
        let size = panelSize(scale: viewModel.petScale)
        let p = FloatingPetPanel(contentSize: size)
        let hosting = PetDragHostingView(rootView: PetFloatingView(viewModel: viewModel))
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]

        hosting.shouldAcceptHit = { [weak self, weak hosting] localPt in
            guard let self = self, let hosting = hosting else { return true }
            return self.viewModel.isPointInInteractiveRegion(localPt, panelSize: hosting.bounds.size)
        }
        hosting.onHoverChanged = { [weak self] hovering in
            self?.viewModel.isHovering = hovering
        }
        hosting.onPositionSaved = { [weak self] origin in
            self?.saveOrigin(origin)
        }
        hosting.onClick = { [weak self] _ in
            guard let self = self else { return }
            if self.viewModel.displayMood.isWaitingAuth {
                self.viewModel.handleAlertClick()
            } else {
                self.viewModel.triggerPlayfulTrick()
            }
        }
        hosting.onRightClick = { [weak self] event in
            guard let self = self, let view = p.contentView else { return }
            NSMenu.popUpContextMenu(self.buildMenu(), with: event, for: view)
        }

        p.contentView = hosting
        p.setFrameOrigin(loadInitialOrigin(size: size))
        p.orderFrontRegardless()
        self.panel = p
    }

    private func panelSize(scale: Double) -> NSSize {
        NSSize(width: round(236 * scale), height: round(236 * scale))
    }

    private func resizePanel(scale: Double) {
        guard let p = panel else { return }
        let oldFrame = p.frame
        let newSize = panelSize(scale: scale)
        // Anchor bottom-center when resizing
        let newOrigin = NSPoint(
            x: oldFrame.midX - newSize.width / 2,
            y: oldFrame.minY
        )
        p.setFrame(NSRect(origin: newOrigin, size: newSize), display: true)
        saveOrigin(newOrigin)
    }

    private func loadInitialOrigin(size: NSSize) -> NSPoint {
        let screens = NSScreen.screens
        let fallbackFrame = NSScreen.main?.visibleFrame
            ?? screens.first?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        if UserDefaults.standard.object(forKey: posXKey) != nil {
            let saved = NSPoint(
                x: UserDefaults.standard.double(forKey: posXKey),
                y: UserDefaults.standard.double(forKey: posYKey)
            )
            let savedRect = NSRect(origin: saved, size: size)
            // Keep position on whichever monitor currently contains its center point
            let center = NSPoint(x: savedRect.midX, y: savedRect.midY)
            if let matching = screens.first(where: { $0.visibleFrame.contains(center) }) {
                let vf = matching.visibleFrame
                return NSPoint(
                    x: max(vf.minX, min(vf.maxX - size.width, saved.x)),
                    y: max(vf.minY, min(vf.maxY - size.height, saved.y))
                )
            }
            return NSPoint(
                x: max(fallbackFrame.minX, min(fallbackFrame.maxX - size.width, saved.x)),
                y: max(fallbackFrame.minY, min(fallbackFrame.maxY - size.height, saved.y))
            )
        }
        return NSPoint(x: fallbackFrame.maxX - size.width - 20, y: fallbackFrame.minY + 16)
    }

    private func saveOrigin(_ origin: NSPoint) {
        UserDefaults.standard.set(Double(origin.x), forKey: posXKey)
        UserDefaults.standard.set(Double(origin.y), forKey: posYKey)
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let item = statusItem else { return }
        item.menu = buildMenu()
        item.button?.performClick(nil)
        item.menu = nil
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        // Header status
        let statusTitle: String
        switch viewModel.displayMood {
        case .waitingAuth(let headline, let title, let extra, _):
            statusTitle = "\(headline): \(title)" + (extra > 0 ? " (+\(extra))" : "")
        case .working(let title, let count):
            statusTitle = "⚡ 运行中 (\(count)): \(title)"
        case .completed(let title):
            statusTitle = "✓ 刚完成: \(title)"
        case .idle:
            statusTitle = viewModel.isAntigravityDetected
                ? "🤖 反重力空闲中"
                : "🤖 独立陪伴模式（未检测到 Antigravity）"
        }
        let header = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        // Active conversations list
        if !viewModel.activeItems.isEmpty {
            menu.addItem(NSMenuItem.separator())
            for conv in viewModel.activeItems.prefix(6) {
                let prefix = conv.isWaitingAuth ? "⏸ " : "⚡ "
                let mi = NSMenuItem(title: prefix + PetMood.truncate(conv.title, maxChars: 24), action: #selector(openAntigravity), keyEquivalent: "")
                mi.target = self
                menu.addItem(mi)
            }
        }

        menu.addItem(NSMenuItem.separator())

        let previewItem = NSMenuItem(title: "🧡 测试授权提醒效果", action: #selector(previewAlert), keyEquivalent: "")
        previewItem.target = self
        menu.addItem(previewItem)

        let flipItem = NSMenuItem(title: "🤸 翻个跟头！", action: #selector(doSomersault), keyEquivalent: "")
        flipItem.target = self
        menu.addItem(flipItem)

        let greetItem = NSMenuItem(title: "🍻 呼叫僚机 / 整两句", action: #selector(doGreet), keyEquivalent: "")
        greetItem.target = self
        menu.addItem(greetItem)

        let openItem = NSMenuItem(title: "🚀 打开 Antigravity", action: #selector(openAntigravity), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        if viewModel.displayMood.isWaitingAuth {
            let dismissItem = NSMenuItem(title: "👌 忽略当前提醒", action: #selector(dismissAlert), keyEquivalent: "")
            dismissItem.target = self
            menu.addItem(dismissItem)
        }

        if viewModel.isSnoozed {
            let resumeItem = NSMenuItem(title: "🔔 恢复授权提醒", action: #selector(resumeAlerts), keyEquivalent: "")
            resumeItem.target = self
            menu.addItem(resumeItem)
        } else {
            let snoozeItem = NSMenuItem(title: "🔕 暂停提醒 30 分钟", action: #selector(snooze30Min), keyEquivalent: "")
            snoozeItem.target = self
            menu.addItem(snoozeItem)
        }

        menu.addItem(NSMenuItem.separator())

        let soundItem = NSMenuItem(title: "提示音提醒", action: #selector(toggleSound), keyEquivalent: "")
        soundItem.state = viewModel.soundEnabled ? .on : .off
        soundItem.target = self
        menu.addItem(soundItem)

        let notifyItem = NSMenuItem(title: "系统通知提醒", action: #selector(toggleNotifications), keyEquivalent: "")
        notifyItem.state = viewModel.notificationsEnabled ? .on : .off
        notifyItem.target = self
        menu.addItem(notifyItem)

        let loginItem = NSMenuItem(title: "开机自启动", action: #selector(toggleLoginItem), keyEquivalent: "")
        loginItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        loginItem.target = self
        menu.addItem(loginItem)

        let workItem = NSMenuItem(title: "显示「运行中」气泡", action: #selector(toggleWorkingBubble), keyEquivalent: "")
        workItem.state = viewModel.showWorkingBubble ? .on : .off
        workItem.target = self
        menu.addItem(workItem)

        let doneItem = NSMenuItem(title: "显示「已完成」气泡", action: #selector(toggleCompletedBubble), keyEquivalent: "")
        doneItem.state = viewModel.showCompletedBubble ? .on : .off
        doneItem.target = self
        menu.addItem(doneItem)

        let hourlyMenu = NSMenu()
        let currentMode = HourlyBotMode(rawValue: viewModel.hourlyBotModeRaw)

        let autoBotItem = NSMenuItem(title: "🎲 每 10 分钟随机换一款（默认）", action: #selector(selectHourlyBotMode(_:)), keyEquivalent: "")
        autoBotItem.representedObject = HourlyBotMode.auto.rawValue
        autoBotItem.state = currentMode == .auto ? .on : .off
        autoBotItem.target = self
        hourlyMenu.addItem(autoBotItem)

        let rollNowItem = NSMenuItem(title: "🔀 立即随机换一款", action: #selector(randomizeBotNow), keyEquivalent: "")
        rollNowItem.target = self
        hourlyMenu.addItem(rollNowItem)

        hourlyMenu.addItem(NSMenuItem.separator())

        var addedClassicSeparator = false
        for spec in HourlyBotCatalog.all {
            if spec.isClassicSeries && !addedClassicSeparator {
                hourlyMenu.addItem(NSMenuItem.separator())
                addedClassicSeparator = true
            }
            let ready = HourlyBotCatalog.hasSprite(for: spec.hour)
            var title = ready ? spec.menuTitle : "\(spec.menuTitle) · 待补图"
            if currentMode == .auto && viewModel.activeHourlyHour == spec.hour {
                title += " · 当前"
            }
            let bi = NSMenuItem(title: title, action: #selector(selectHourlyBotMode(_:)), keyEquivalent: "")
            bi.representedObject = HourlyBotMode.fixed(spec.hour).rawValue
            bi.state = currentMode == .fixed(spec.hour) ? .on : .off
            bi.isEnabled = ready
            bi.target = self
            hourlyMenu.addItem(bi)
        }
        let readyCount = HourlyBotCatalog.all.filter { HourlyBotCatalog.hasSprite(for: $0.hour) }.count
        let hourlyRoot = NSMenuItem(title: "🎭 桌宠造型（\(readyCount) 款 · 10 分钟随机）", action: nil, keyEquivalent: "")
        hourlyRoot.submenu = hourlyMenu
        menu.addItem(hourlyRoot)

        let freqMenu = NSMenu()
        for freq in ProactiveFrequency.allCases {
            let fi = NSMenuItem(title: freq.label, action: #selector(changeFrequency(_:)), keyEquivalent: "")
            fi.representedObject = freq.rawValue
            fi.state = viewModel.proactiveFrequency == freq ? .on : .off
            fi.target = self
            freqMenu.addItem(fi)
        }
        let freqRoot = NSMenuItem(title: "互动频率", action: nil, keyEquivalent: "")
        freqRoot.submenu = freqMenu
        menu.addItem(freqRoot)

        // Size submenu
        let sizeMenu = NSMenu()
        for (label, val) in [("迷你 (0.75x)", 0.75), ("标准 (1.0x)", 1.0), ("偏大 (1.3x)", 1.3)] {
            let si = NSMenuItem(title: label, action: #selector(changeSize(_:)), keyEquivalent: "")
            si.representedObject = val
            si.state = abs(viewModel.petScale - val) < 0.05 ? .on : .off
            si.target = self
            sizeMenu.addItem(si)
        }
        let sizeRoot = NSMenuItem(title: "桌宠大小", action: nil, keyEquivalent: "")
        sizeRoot.submenu = sizeMenu
        menu.addItem(sizeRoot)

        let resetItem = NSMenuItem(title: "📍 回到屏幕右下角", action: #selector(resetPosition), keyEquivalent: "")
        resetItem.target = self
        menu.addItem(resetItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "退出反重力桌宠", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    @objc private func previewAlert() {
        viewModel.triggerDemoAlert(duration: 4.5)
    }

    @objc private func doSomersault() {
        viewModel.performSomersaultNow()
    }

    @objc private func doGreet() {
        viewModel.greetUserNow()
    }

    @objc private func selectHourlyBotMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String {
            viewModel.setHourlyBotMode(HourlyBotMode(rawValue: raw))
        }
    }

    @objc private func randomizeBotNow() {
        viewModel.randomizeBotNow()
    }

    @objc private func changeFrequency(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String,
           let freq = ProactiveFrequency(rawValue: raw) {
            viewModel.proactiveFrequency = freq
        }
    }

    @objc private func openAntigravity() {
        viewModel.openAntigravity()
    }

    @objc private func toggleSound() {
        viewModel.soundEnabled.toggle()
    }

    @objc private func toggleNotifications() {
        viewModel.notificationsEnabled.toggle()
    }

    @objc private func dismissAlert() {
        viewModel.dismissCurrentAlert()
    }

    @objc private func snooze30Min() {
        viewModel.snoozeAlerts(minutes: 30)
    }

    @objc private func resumeAlerts() {
        viewModel.snoozeAlerts(minutes: 0)
    }

    @objc private func toggleLoginItem() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
                viewModel.showChatBubble("已关闭开机自启动", duration: 3.0)
            } else {
                try service.register()
                viewModel.showChatBubble("已开启开机自启动", duration: 3.0)
            }
        } catch {
            viewModel.showChatBubble("开机自启设置失败（请将 App 移入应用程序目录后重试）", duration: 4.5)
        }
    }

    @objc private func toggleWorkingBubble() {
        viewModel.showWorkingBubble.toggle()
    }

    @objc private func toggleCompletedBubble() {
        viewModel.showCompletedBubble.toggle()
    }

    @objc private func changeSize(_ sender: NSMenuItem) {
        if let val = sender.representedObject as? Double {
            viewModel.petScale = val
        }
    }

    @objc private func resetPosition() {
        guard let p = panel else { return }
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: screenFrame.maxX - p.frame.width - 20, y: screenFrame.minY + 16)
        p.setFrameOrigin(origin)
        saveOrigin(origin)
    }

    @objc private func quitApp() {
        viewModel.shutdown()
        NSApp.terminate(nil)
    }
}

@main
enum AgyPetMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = MainActor.assumeIsolated { AppDelegate() }
        app.delegate = delegate
        app.run()
    }
}
