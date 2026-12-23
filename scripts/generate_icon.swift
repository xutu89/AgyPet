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

let rect = CGRect(x: 0, y: 0, width: size, height: size)
let squircle = CGPath(roundedRect: rect.insetBy(dx: 56, dy: 56), cornerWidth: 220, cornerHeight: 220, transform: nil)
ctx.addPath(squircle)
ctx.clip()

let colors = [
    CGColor(red: 0.09, green: 0.12, blue: 0.18, alpha: 1.0),
    CGColor(red: 0.06, green: 0.08, blue: 0.13, alpha: 1.0)
] as CFArray
if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: size), end: CGPoint(x: size, y: 0), options: [])
}

if !spritePath.isEmpty,
   let img = NSImage(contentsOfFile: spritePath)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
    ctx.draw(img, in: CGRect(x: 150, y: 90, width: 724, height: 860))
}

// Little orange alert pill badge top-right
ctx.setFillColor(CGColor(red: 1.0, green: 0.56, blue: 0.10, alpha: 1.0))
ctx.fillEllipse(in: CGRect(x: 700, y: 700, width: 170, height: 170))
ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
ctx.fill(CGRect(x: 754, y: 745, width: 22, height: 80))
ctx.fill(CGRect(x: 794, y: 745, width: 22, height: 80))

ctx.resetClip()
ctx.addPath(squircle)
ctx.setStrokeColor(CGColor(red: 0.25, green: 0.82, blue: 0.98, alpha: 0.55))
ctx.setLineWidth(10)
ctx.strokePath()

guard let cg = ctx.makeImage(),
      let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else {
    fatalError("Failed to save icon")
}
try png.write(to: URL(fileURLWithPath: outPath))
print("Generated icon: \(outPath)")
