import AppKit
import CoreGraphics

let args = CommandLine.arguments
let outPath = args.count > 1 ? args[1] : "icon_1024.png"
let spritePath = args.count > 2 ? args[2] : ""
let size = 1024

let cs = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: cs,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else { fatalError("CGContext failed") }

ctx.interpolationQuality = .high

let rect = CGRect(x: 0, y: 0, width: size, height: size)
let squircleRect = rect.insetBy(dx: 72, dy: 72)
let squircle = CGPath(roundedRect: squircleRect, cornerWidth: 204, cornerHeight: 204, transform: nil)

ctx.saveGState()
ctx.addPath(squircle)
ctx.clip()

// Luminous Apple-style morning sky -> pearl white -> warm champagne mist gradient
let bgColors = [
    CGColor(red: 0.82, green: 0.90, blue: 0.98, alpha: 1.0), // airy morning sky top
    CGColor(red: 0.95, green: 0.97, blue: 0.995, alpha: 1.0), // clean pearl center
    CGColor(red: 0.95, green: 0.90, blue: 0.83, alpha: 1.0)  // subtle warm champagne bottom
] as CFArray
if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.56, 1.0]) {
    ctx.drawLinearGradient(
        grad,
        start: CGPoint(x: CGFloat(size) * 0.5, y: squircleRect.maxY),
        end: CGPoint(x: CGFloat(size) * 0.5, y: squircleRect.minY),
        options: []
    )
}

// Soft top-left sunlit studio bloom (startRadius = 0 so no center hole)
let bloomColors = [
    CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.58),
    CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
] as CFArray
if let bloom = CGGradient(colorsSpace: cs, colors: bloomColors, locations: [0.0, 1.0]) {
    let pt = CGPoint(x: CGFloat(size) * 0.30, y: CGFloat(size) * 0.80)
    ctx.drawRadialGradient(bloom, startCenter: pt, startRadius: 0, endCenter: pt, endRadius: 500, options: [.drawsBeforeStartLocation])
}

// Soft floating contact shadow ellipse beneath the robot (startRadius = 0)
let shadowColors = [
    CGColor(red: 0.24, green: 0.30, blue: 0.42, alpha: 0.22),
    CGColor(red: 0.24, green: 0.30, blue: 0.42, alpha: 0.0)
] as CFArray
if let shadowGrad = CGGradient(colorsSpace: cs, colors: shadowColors, locations: [0.0, 1.0]) {
    ctx.saveGState()
    ctx.translateBy(x: CGFloat(size) * 0.5, y: 196)
    ctx.scaleBy(x: 1.0, y: 0.24)
    ctx.drawRadialGradient(shadowGrad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 215, options: [.drawsBeforeStartLocation])
    ctx.restoreGState()
}

// Draw Morning Capsule Bot centered with soft 3D lift shadow so white ceramic pops cleanly
if !spritePath.isEmpty,
   let img = NSImage(contentsOfFile: spritePath)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
    let targetBox: CGFloat = 770
    let iw = CGFloat(img.width)
    let ih = CGFloat(img.height)
    let scale = min(targetBox / iw, targetBox / ih)
    let dw = iw * scale
    let dh = ih * scale
    let dx = (CGFloat(size) - dw) / 2.0
    let dy = (CGFloat(size) - dh) / 2.0 + 18.0

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -20),
        blur: 38,
        color: CGColor(red: 0.16, green: 0.22, blue: 0.34, alpha: 0.22)
    )
    ctx.draw(img, in: CGRect(x: dx, y: dy, width: dw, height: dh))
    ctx.restoreGState()
}

// Subtle inner glass highlight bevel
let innerSquircle = CGPath(roundedRect: squircleRect.insetBy(dx: 3, dy: 3), cornerWidth: 201, cornerHeight: 201, transform: nil)
ctx.addPath(innerSquircle)
ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.85))
ctx.setLineWidth(5)
ctx.strokePath()

ctx.restoreGState()

// Hairline neutral edge for clean definition on white Finder backgrounds
ctx.addPath(squircle)
ctx.setStrokeColor(CGColor(red: 0.62, green: 0.68, blue: 0.78, alpha: 0.32))
ctx.setLineWidth(3)
ctx.strokePath()

guard let cg = ctx.makeImage(),
      let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else {
    fatalError("Failed to save icon")
}
try png.write(to: URL(fileURLWithPath: outPath))
print("Generated icon: \(outPath)")
