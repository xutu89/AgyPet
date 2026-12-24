import AppKit
import SwiftUI

@MainActor
public final class PetDragHostingView<Content: View>: NSHostingView<Content> {
    public var onClick: ((NSPoint) -> Void)?
    public var onRightClick: ((NSEvent) -> Void)?
    public var onHoverChanged: ((Bool) -> Void)?
    public var onPositionSaved: ((NSPoint) -> Void)?

    private var dragStartMouse: NSPoint?
    private var dragStartOrigin: NSPoint?
    private var didDrag = false
    private var trackingArea: NSTrackingArea?

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    public var shouldAcceptHit: ((NSPoint) -> Bool)?

    public override func hitTest(_ point: NSPoint) -> NSView? {
        let local = superview != nil ? convert(point, from: superview) : point
        guard bounds.contains(local) else { return nil }
        if let checker = shouldAcceptHit {
            // Normalize to bottom-up coordinates (y = 0 at bottom) since NSHostingView.isFlipped is true
            let normalizedY = isFlipped ? (bounds.height - local.y) : local.y
            let bottomUpPoint = NSPoint(x: local.x, y: normalizedY)
            return checker(bottomUpPoint) ? self : nil
        }
        return self
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    public override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHoverChanged?(true)
    }

    public override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHoverChanged?(false)
    }

    public override func mouseDown(with event: NSEvent) {
        dragStartMouse = NSEvent.mouseLocation
        dragStartOrigin = window?.frame.origin
        didDrag = false
    }

    public override func mouseDragged(with event: NSEvent) {
        guard let startMouse = dragStartMouse,
              let startOrigin = dragStartOrigin,
              let win = window else { return }
        let current = NSEvent.mouseLocation
        let dx = current.x - startMouse.x
        let dy = current.y - startMouse.y
        if hypot(dx, dy) > 8 {
            didDrag = true
            win.setFrameOrigin(NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy))
        }
    }

    public override func mouseUp(with event: NSEvent) {
        guard let win = window else { return }
        if didDrag {
            onPositionSaved?(win.frame.origin)
        } else {
            let localPt = convert(event.locationInWindow, from: nil)
            onClick?(localPt)
        }
        dragStartMouse = nil
        dragStartOrigin = nil
        didDrag = false
    }

    public override func rightMouseDown(with event: NSEvent) {
        onRightClick?(event)
    }
}

@MainActor
public final class FloatingPetPanel: NSPanel {
    public init(contentSize: NSSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        self.isOpaque = false
        self.backgroundColor = .clear
        // Critical: disable WindowServer shadow so transparent bubble changes never leave ghost boxes
        self.hasShadow = false
        self.level = .floating
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        self.hidesOnDeactivate = false
        self.isMovableByWindowBackground = false
        self.ignoresMouseEvents = false
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }
}
