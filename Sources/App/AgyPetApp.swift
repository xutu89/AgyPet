import AppKit
import SwiftUI
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let viewModel = PetViewModel()
    private var panel: FloatingPetPanel?
    private var statusItem: NSStatusItem?
    private var cancellables: Set<AnyCancellable> = []

    private let posXKey = "petOriginX_v2"
    private let posYKey = "petOriginY_v2"

    func applicationDidFinishLaunching(_ notification: Notification) {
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

        hosting.onHoverChanged = { [weak self] hovering in
            self?.viewModel.isHovering = hovering
        }
        hosting.onPositionSaved = { [weak self] origin in
            self?.saveOrigin(origin)
        }
        hosting.onClick = { [weak self] _ in
            guard let self = self else { return }
            if self.viewModel.displayMood.isWaitingAuth {
                self.viewModel.openAntigravity()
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
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        if UserDefaults.standard.object(forKey: posXKey) != nil {
            let x = UserDefaults.standard.double(forKey: posXKey)
            let y = UserDefaults.standard.double(forKey: posYKey)
            let clampedX = max(screenFrame.minX, min(screenFrame.maxX - size.width, x))
            let clampedY = max(screenFrame.minY, min(screenFrame.maxY - size.height, y))
            return NSPoint(x: clampedX, y: clampedY)
        }
        return NSPoint(x: screenFrame.maxX - size.width - 20, y: screenFrame.minY + 16)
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
            statusTitle = "🤖 反重力空闲中"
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

        menu.addItem(NSMenuItem.separator())

        let soundItem = NSMenuItem(title: "提示音提醒", action: #selector(toggleSound), keyEquivalent: "")
        soundItem.state = viewModel.soundEnabled ? .on : .off
        soundItem.target = self
        menu.addItem(soundItem)

        let workItem = NSMenuItem(title: "显示「运行中」气泡", action: #selector(toggleWorkingBubble), keyEquivalent: "")
        workItem.state = viewModel.showWorkingBubble ? .on : .off
        workItem.target = self
        menu.addItem(workItem)

        let doneItem = NSMenuItem(title: "显示「已完成」气泡", action: #selector(toggleCompletedBubble), keyEquivalent: "")
        doneItem.state = viewModel.showCompletedBubble ? .on : .off
        doneItem.target = self
        menu.addItem(doneItem)

        let skinMenu = NSMenu()
        let weatherHeaderTitle: String
        if let w = viewModel.latestWeather {
            weatherHeaderTitle = "📍 实况: \(w.summaryText)"
        } else if viewModel.skinSelectionRaw == "auto" {
            weatherHeaderTitle = "📍 实况: 自动获取中…"
        } else {
            weatherHeaderTitle = "📍 当前: 手动锁定皮肤（离线）"
        }
        let weatherHeader = NSMenuItem(title: weatherHeaderTitle, action: nil, keyEquivalent: "")
        weatherHeader.isEnabled = false
        skinMenu.addItem(weatherHeader)

        let refreshWeatherItem = NSMenuItem(title: "🔄 立即刷新实时天气", action: #selector(refreshWeatherNow), keyEquivalent: "")
        refreshWeatherItem.target = self
        skinMenu.addItem(refreshWeatherItem)

        skinMenu.addItem(NSMenuItem.separator())

        let autoSkinItem = NSMenuItem(title: "🌍 自动跟随实时天气 (默认)", action: #selector(selectSkinMode(_:)), keyEquivalent: "")
        autoSkinItem.representedObject = "auto"
        autoSkinItem.state = viewModel.skinSelectionRaw == "auto" ? .on : .off
        autoSkinItem.target = self
        skinMenu.addItem(autoSkinItem)

        skinMenu.addItem(NSMenuItem.separator())

        for skin in WeatherSkin.allCases {
            let si = NSMenuItem(title: skin.menuTitle, action: #selector(selectSkinMode(_:)), keyEquivalent: "")
            si.representedObject = skin.rawValue
            si.state = viewModel.skinSelectionRaw == skin.rawValue ? .on : .off
            si.target = self
            skinMenu.addItem(si)
        }
        let skinRoot = NSMenuItem(title: "🌤️ 天气皮肤", action: nil, keyEquivalent: "")
        skinRoot.submenu = skinMenu
        menu.addItem(skinRoot)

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

    @objc private func refreshWeatherNow() {
        viewModel.refreshWeather(showFeedback: true)
    }

    @objc private func selectSkinMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String {
            viewModel.setSkinSelection(SkinSelectionMode(rawValue: raw))
        }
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
