import AppKit
import CoreGraphics
import SwiftUI
import Foundation

// Run from /Users/evan/Documents/xutu89/AgyPet so bundled Resources/*.png resolve cleanly.

private let outDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("docs/screenshots", isDirectory: true)

private func ensureDir(_ url: URL) throws {
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
}

@MainActor
private func renderPetCGImage(scale: Double = 1.45, configure: (PetViewModel) -> Void) -> CGImage? {
    let vm = PetViewModel()
    vm.shutdown() // Stop live polling/animation timers so state stays deterministic
    vm.petScale = scale
    vm.showWorkingBubble = true
    vm.showCompletedBubble = true
    vm.isHovering = false
    configure(vm)

    let view = PetFloatingView(viewModel: vm)
    let size = CGSize(width: round(236 * scale), height: round(236 * scale))

    // Try SwiftUI ImageRenderer first (macOS 14+ sharp @2x transparent snapshot), fallback to NSHostingView
    let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
    renderer.scale = 2.0
    if let cg = renderer.cgImage {
        return cg
    }

    let hosting = NSHostingView(rootView: view)
    hosting.frame = NSRect(origin: .zero, size: size)
    let win = NSWindow(
        contentRect: NSRect(origin: CGPoint(x: -4000, y: -4000), size: size),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    win.isOpaque = false
    win.backgroundColor = .clear
    win.contentView = hosting
    hosting.layoutSubtreeIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))

    guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return nil }
    hosting.cacheDisplay(in: hosting.bounds, to: rep)
    return rep.cgImage
}

private func makeContext(width: Int, height: Int) -> CGContext {
    let cs = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    guard let ctx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: cs,
        bitmapInfo: info
    ) else {
        fatalError("CGContext creation failed")
    }
    return ctx
}

private func savePNG(_ ctx: CGContext, filename: String) {
    guard let cg = ctx.makeImage(),
          let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else {
        fatalError("Failed to encode \(filename)")
    }
    let url = outDir.appendingPathComponent(filename)
    try! png.write(to: url)
    print("Saved \(url.path) (\(cg.width)x\(cg.height))")
}

private func drawText(
    _ text: String,
    at point: CGPoint,
    font: NSFont,
    color: NSColor,
    in ctx: CGContext,
    centered: Bool = false,
    rightAligned: Bool = false
) {
    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color
    ]
    let ns = text as NSString
    let sz = ns.size(withAttributes: attrs)
    var origin = point
    if centered {
        origin.x -= sz.width / 2
    } else if rightAligned {
        origin.x -= sz.width
    }
    ns.draw(at: origin, withAttributes: attrs)
    NSGraphicsContext.restoreGraphicsState()
}

private func drawBackdrop(ctx: CGContext, width: Int, height: Int) {
    let cs = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.055, green: 0.075, blue: 0.115, alpha: 1.0),
        CGColor(red: 0.035, green: 0.048, blue: 0.078, alpha: 1.0)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: height), end: CGPoint(x: width, y: 0), options: [])
    }

    // Subtle dot grid
    ctx.setFillColor(CGColor(red: 0.55, green: 0.72, blue: 0.92, alpha: 0.055))
    let step = 32
    for y in stride(from: 20, to: height, by: step) {
        for x in stride(from: 20, to: width, by: step) {
            ctx.fillEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
        }
    }
}

private func drawRadialGlow(ctx: CGContext, center: CGPoint, radius: CGFloat, r: CGFloat, g: CGFloat, b: CGFloat, alpha: CGFloat) {
    let cs = CGColorSpaceCreateDeviceRGB()
    let colors = [
        CGColor(red: r, green: g, blue: b, alpha: alpha),
        CGColor(red: r, green: g, blue: b, alpha: 0.0)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            grad,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: radius,
            options: []
        )
    }
}

private func drawRoundedCard(ctx: CGContext, rect: CGRect, radius: CGFloat, fill: CGColor, stroke: CGColor, lineWidth: CGFloat = 1.5) {
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.addPath(path)
    ctx.setFillColor(fill)
    ctx.fillPath()
    ctx.addPath(path)
    ctx.setStrokeColor(stroke)
    ctx.setLineWidth(lineWidth)
    ctx.strokePath()
}

private func drawSyntheticCodeEditor(ctx: CGContext, rect: CGRect, menuBarStatus: String) {
    // Window frame
    drawRoundedCard(
        ctx: ctx,
        rect: rect,
        radius: 16,
        fill: CGColor(red: 0.075, green: 0.095, blue: 0.14, alpha: 0.94),
        stroke: CGColor(red: 0.35, green: 0.45, blue: 0.62, alpha: 0.25),
        lineWidth: 1.5
    )

    // Window titlebar
    let barY = rect.maxY - 38
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.07))
    ctx.setLineWidth(1)
    ctx.move(to: CGPoint(x: rect.minX, y: barY))
    ctx.addLine(to: CGPoint(x: rect.maxX, y: barY))
    ctx.strokePath()

    // Traffic lights
    let dotColors: [CGColor] = [
        CGColor(red: 0.98, green: 0.38, blue: 0.36, alpha: 0.9),
        CGColor(red: 0.98, green: 0.74, blue: 0.22, alpha: 0.9),
        CGColor(red: 0.22, green: 0.80, blue: 0.42, alpha: 0.9)
    ]
    for (idx, col) in dotColors.enumerated() {
        ctx.setFillColor(col)
        ctx.fillEllipse(in: CGRect(x: rect.minX + 18 + CGFloat(idx) * 20, y: barY + 13, width: 12, height: 12))
    }

    drawText(
        "AntigravityMonitor.swift",
        at: CGPoint(x: rect.minX + 86, y: barY + 11),
        font: NSFont.monospacedSystemFont(ofSize: 13, weight: .medium),
        color: NSColor(white: 0.72, alpha: 0.7),
        in: ctx
    )

    // Abstract syntax-colored code bars (clipped cleanly inside window frame)
    let lineSpecs: [(CGFloat, [(CGFloat, CGColor)])] = [
        (0, [(64, CGColor(red: 0.45, green: 0.72, blue: 1.0, alpha: 0.35)), (110, CGColor(red: 0.85, green: 0.90, blue: 0.98, alpha: 0.16))]),
        (24, [(90, CGColor(red: 0.25, green: 0.82, blue: 0.98, alpha: 0.28)), (150, CGColor(red: 0.85, green: 0.90, blue: 0.98, alpha: 0.12))]),
        (24, [(54, CGColor(red: 0.98, green: 0.65, blue: 0.26, alpha: 0.28)), (128, CGColor(red: 0.85, green: 0.90, blue: 0.98, alpha: 0.14)), (70, CGColor(red: 0.24, green: 0.88, blue: 0.60, alpha: 0.24))]),
        (24, [(140, CGColor(red: 0.85, green: 0.90, blue: 0.98, alpha: 0.11))]),
        (0, []),
        (0, [(76, CGColor(red: 0.45, green: 0.72, blue: 1.0, alpha: 0.30)), (160, CGColor(red: 0.85, green: 0.90, blue: 0.98, alpha: 0.14))]),
        (24, [(112, CGColor(red: 0.24, green: 0.88, blue: 0.60, alpha: 0.24)), (96, CGColor(red: 0.85, green: 0.90, blue: 0.98, alpha: 0.12))]),
        (24, [(188, CGColor(red: 0.85, green: 0.90, blue: 0.98, alpha: 0.10))]),
        (24, [(82, CGColor(red: 0.98, green: 0.65, blue: 0.26, alpha: 0.24)), (116, CGColor(red: 0.85, green: 0.90, blue: 0.98, alpha: 0.13))]),
        (48, [(132, CGColor(red: 0.25, green: 0.82, blue: 0.98, alpha: 0.22))]),
        (24, [(64, CGColor(red: 0.85, green: 0.90, blue: 0.98, alpha: 0.12))])
    ]

    var y = barY - 34
    for (idx, (indent, segs)) in lineSpecs.enumerated() {
        drawText(
            String(format: "%2d", idx + 1),
            at: CGPoint(x: rect.minX + 20, y: y - 1),
            font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
            color: NSColor(white: 0.55, alpha: 0.35),
            in: ctx
        )
        var x = rect.minX + 48 + indent
        for (segW, color) in segs {
            let maxSegW = min(segW, rect.maxX - x - 24)
            if maxSegW > 12 {
                let p = CGPath(roundedRect: CGRect(x: x, y: y, width: maxSegW, height: 10), cornerWidth: 4, cornerHeight: 4, transform: nil)
                ctx.addPath(p)
                ctx.setFillColor(color)
                ctx.fillPath()
            }
            x += segW + 10
        }
        y -= 26
    }

    // Simulated macOS top-right menu bar chip
    let chipRect = CGRect(x: rect.maxX - 166, y: rect.maxY + 12, width: 166, height: 32)
    drawRoundedCard(
        ctx: ctx,
        rect: chipRect,
        radius: 10,
        fill: CGColor(red: 0.11, green: 0.14, blue: 0.21, alpha: 0.94),
        stroke: CGColor(red: 0.45, green: 0.60, blue: 0.80, alpha: 0.30),
        lineWidth: 1.0
    )
    drawText(
        "Wi-Fi   \(menuBarStatus)   18:30",
        at: CGPoint(x: chipRect.midX, y: chipRect.minY + 8),
        font: NSFont.systemFont(ofSize: 13, weight: .medium),
        color: NSColor(white: 0.94, alpha: 0.92),
        in: ctx,
        centered: true
    )
}

@MainActor
private func drawPet(cg: CGImage, centerX: CGFloat, bottomY: CGFloat, drawSize: CGFloat, in ctx: CGContext) {
    let rect = CGRect(x: centerX - drawSize / 2, y: bottomY, width: drawSize, height: drawSize)
    ctx.interpolationQuality = .high
    ctx.draw(cg, in: rect)
}

@MainActor
private func buildHeroBanner() {
    let W = 1280, H = 560
    let ctx = makeContext(width: W, height: H)
    drawBackdrop(ctx: ctx, width: W, height: H)

    // Subtle header title
    drawText(
        "AgyPet · 反重力桌宠",
        at: CGPoint(x: CGFloat(W) / 2, y: CGFloat(H) - 56),
        font: NSFont.systemFont(ofSize: 30, weight: .bold),
        color: NSColor(red: 0.95, green: 0.97, blue: 1.0, alpha: 1.0),
        in: ctx,
        centered: true
    )
    drawText(
        "556 KB 原生 macOS 赛博僚机 · 零联网只读盯盘 · 授权 / Submit / 选择题绝不漏报",
        at: CGPoint(x: CGFloat(W) / 2, y: CGFloat(H) - 86),
        font: NSFont.systemFont(ofSize: 15, weight: .medium),
        color: NSColor(red: 0.62, green: 0.72, blue: 0.86, alpha: 0.90),
        in: ctx,
        centered: true
    )

    let cardW: CGFloat = 376
    let cardH: CGFloat = 398
    let gap: CGFloat = 28
    let startX = (CGFloat(W) - (cardW * 3 + gap * 2)) / 2
    let cardY: CGFloat = 46

    struct PanelSpec {
        let title: String
        let sub: String
        let glow: (CGFloat, CGFloat, CGFloat, CGFloat)
        let border: CGColor
        let highlight: Bool
        let configure: (PetViewModel) -> Void
    }

    let panels: [PanelSpec] = [
        PanelSpec(
            title: "赛博僚机伴跑",
            sub: "自动翻跟头 · 150 条硬核台词",
            glow: (0.15, 0.82, 0.98, 0.16),
            border: CGColor(red: 0.25, green: 0.78, blue: 0.96, alpha: 0.34),
            highlight: false,
            configure: { vm in
                vm.displayMood = .working(title: "重构核心存储层", count: 1)
                vm.chatMessage = "🛸 硅基小弟正在搬砖，架构师请先喝口茶"
                vm.floatPhase = 0.8
            }
        ),
        PanelSpec(
            title: "高优授权精准拦截",
            sub: "捕获 WAITING / Submit / ask_question",
            glow: (1.0, 0.50, 0.10, 0.26),
            border: CGColor(red: 1.0, green: 0.56, blue: 0.14, alpha: 0.72),
            highlight: true,
            configure: { vm in
                vm.displayMood = .waitingAuth(
                    headline: "📤 等你点 Submit 传文件",
                    title: "自动化构建流水线",
                    extraCount: 0,
                    conversationId: "demo"
                )
                vm.floatPhase = 1.2
            }
        ),
        PanelSpec(
            title: "5 秒防抖收工绿灯",
            sub: "告别长任务编译途中的假完成",
            glow: (0.16, 0.88, 0.58, 0.18),
            border: CGColor(red: 0.18, green: 0.86, blue: 0.58, alpha: 0.38),
            highlight: false,
            configure: { vm in
                vm.displayMood = .completed(title: "核心模块重构")
                vm.chatMessage = nil
                vm.floatPhase = 0.4
            }
        )
    ]

    for (idx, p) in panels.enumerated() {
        let x = startX + CGFloat(idx) * (cardW + gap)
        let rect = CGRect(x: x, y: cardY, width: cardW, height: cardH)
        let fill = p.highlight
            ? CGColor(red: 0.11, green: 0.10, blue: 0.13, alpha: 0.90)
            : CGColor(red: 0.08, green: 0.105, blue: 0.16, alpha: 0.86)
        drawRoundedCard(ctx: ctx, rect: rect, radius: 22, fill: fill, stroke: p.border, lineWidth: p.highlight ? 2.0 : 1.2)

        ctx.saveGState()
        let clip = CGPath(roundedRect: rect, cornerWidth: 22, cornerHeight: 22, transform: nil)
        ctx.addPath(clip)
        ctx.clip()
        drawRadialGlow(
            ctx: ctx,
            center: CGPoint(x: rect.midX, y: rect.minY + 185),
            radius: 175,
            r: p.glow.0, g: p.glow.1, b: p.glow.2, alpha: p.glow.3
        )
        ctx.restoreGState()

        if let cg = renderPetCGImage(scale: 1.42, configure: p.configure) {
            drawPet(cg: cg, centerX: rect.midX, bottomY: rect.minY + 66, drawSize: 318, in: ctx)
        }

        if p.highlight {
            let badgeRect = CGRect(x: rect.midX - 58, y: rect.maxY - 36, width: 116, height: 22)
            drawRoundedCard(
                ctx: ctx,
                rect: badgeRect,
                radius: 11,
                fill: CGColor(red: 1.0, green: 0.48, blue: 0.08, alpha: 0.22),
                stroke: CGColor(red: 1.0, green: 0.58, blue: 0.16, alpha: 0.65),
                lineWidth: 1.0
            )
            drawText(
                "核心痛点",
                at: CGPoint(x: badgeRect.midX, y: badgeRect.minY + 4),
                font: NSFont.systemFont(ofSize: 11, weight: .bold),
                color: NSColor(red: 1.0, green: 0.78, blue: 0.45, alpha: 1.0),
                in: ctx,
                centered: true
            )
        }

        drawText(
            p.title,
            at: CGPoint(x: rect.midX, y: rect.minY + 38),
            font: NSFont.systemFont(ofSize: 18, weight: .bold),
            color: NSColor(white: 0.96, alpha: 1.0),
            in: ctx,
            centered: true
        )
        drawText(
            p.sub,
            at: CGPoint(x: rect.midX, y: rect.minY + 16),
            font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
            color: NSColor(red: 0.64, green: 0.73, blue: 0.85, alpha: 0.88),
            in: ctx,
            centered: true
        )
    }

    savePNG(ctx, filename: "hero_banner.png")
}

@MainActor
private func buildCloseup(
    filename: String,
    menuBarStatus: String,
    glow: (CGFloat, CGFloat, CGFloat, CGFloat),
    caption: String,
    configure: (PetViewModel) -> Void
) {
    let W = 640, H = 480
    let ctx = makeContext(width: W, height: H)
    drawBackdrop(ctx: ctx, width: W, height: H)

    let editorRect = CGRect(x: 34, y: 58, width: 572, height: 356)
    drawSyntheticCodeEditor(ctx: ctx, rect: editorRect, menuBarStatus: menuBarStatus)

    drawRadialGlow(ctx: ctx, center: CGPoint(x: 444, y: 198), radius: 190, r: glow.0, g: glow.1, b: glow.2, alpha: glow.3)

    if let cg = renderPetCGImage(scale: 1.48, configure: configure) {
        drawPet(cg: cg, centerX: 438, bottomY: 68, drawSize: 326, in: ctx)
    }

    // Bottom subtle caption
    drawText(
        caption,
        at: CGPoint(x: 34, y: 24),
        font: NSFont.systemFont(ofSize: 14, weight: .semibold),
        color: NSColor(red: 0.72, green: 0.80, blue: 0.90, alpha: 0.90),
        in: ctx
    )

    savePNG(ctx, filename: filename)
}

@MainActor
private func run() {
    try! ensureDir(outDir)
    _ = NSApplication.shared

    buildHeroBanner()

    buildCloseup(
        filename: "alert_closeup.png",
        menuBarStatus: "🤖⏸",
        glow: (1.0, 0.50, 0.10, 0.28),
        caption: "终端权限 / 文件上传卡住时亮橙灯，点击直达 Antigravity"
    ) { vm in
        vm.displayMood = .waitingAuth(
            headline: "🔒 终端命令等你点允许",
            title: "数据库迁移脚本",
            extraCount: 0,
            conversationId: "demo"
        )
        vm.floatPhase = 1.15
    }

    buildCloseup(
        filename: "wingman_stunt.png",
        menuBarStatus: "🤖⚡",
        glow: (0.15, 0.82, 0.98, 0.22),
        caption: "自动无重力空翻 + 150 条不重复程序员老搭子台词"
    ) { vm in
        vm.displayMood = .working(title: "自动化回归测试", count: 1)
        vm.activeTrick = .backflip
        vm.trickProgress = 0.22
        vm.chatMessage = "⚡ 一眼看穿根因，这直觉是十年攒出来的"
        vm.floatPhase = 1.5
    }

    buildCloseup(
        filename: "completed_closeup.png",
        menuBarStatus: "🤖✓",
        glow: (0.16, 0.88, 0.58, 0.24),
        caption: "连续 5 秒空闲防抖确认后亮绿灯，零假报完成"
    ) { vm in
        vm.displayMood = .completed(title: "全量测试回归")
        vm.chatMessage = nil
        vm.floatPhase = 0.35
    }
}

@main
struct ScreenshotRunner {
    @MainActor
    static func main() {
        run()
        exit(0)
    }
}
