import AppKit
import SwiftUI
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let viewModel = PetViewModel()
    private var panel: FloatingPetPanel?
    private var statusItem: NSStatusItem?
    private var cancellables: Set<AnyCancellable> = []

    private let posXKey = "petOriginX"
    private let posYKey = "petOriginY"

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMenuBar()
        setupFloatingPanel()

        viewModel.onScaleChanged = { [weak self] newScale in
            self?.resizePanel(scale: newScale)
        }

        // Brief friendly greeting preview on first launch if requested via --demo-once
        if CommandLine.arguments.contains("--demo-once") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.viewModel.triggerDemoAlert(duration: 6.0)
            }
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
        hosting.onClick = { [weak self] localPoint in
            guard let self = self else { return }
            let isBubbleArea = localPoint.y > (hosting.bounds.height - 80 * CGFloat(self.viewModel.petScale))
            if self.viewModel.displayMood.isWaitingAuth || isBubbleArea {
                self.viewModel.openAntigravity()
            } else {
                self.viewModel.triggerHop()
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
        NSSize(width: round(292 * scale), height: round(320 * scale))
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
        return NSPoint(x: screenFrame.maxX - size.width - 28, y: screenFrame.minY + 18)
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
        case .waitingAuth(let title, let extra, _):
            statusTitle = "⏸ 等待授权: \(title)" + (extra > 0 ? " (+\(extra))" : "")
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

        let previewItem = NSMenuItem(title: "🧡 预览「AI 等你授权」提醒", action: #selector(previewAlert), keyEquivalent: "")
        previewItem.target = self
        menu.addItem(previewItem)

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

        // Size submenu
        let sizeMenu = NSMenu()
        for (label, val) in [("小号 (0.82x)", 0.82), ("标准 (1.0x)", 1.0), ("大号 (1.22x)", 1.22)] {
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
        viewModel.triggerDemoAlert(duration: 6.5)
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
        let origin = NSPoint(x: screenFrame.maxX - p.frame.width - 28, y: screenFrame.minY + 18)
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
