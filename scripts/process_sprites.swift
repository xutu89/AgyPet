import AppKit
import CoreGraphics
import Foundation

// Usage: swiftc -O process_sprites.swift -o process_sprites && ./process_sprites <input.png> <output.png> [width] [height]
// Also supports: ./process_sprites --qa <idle.png> <alert.png> <qa_out.png>

private func rgbToHSV(r: Double, g: Double, b: Double) -> (h: Double, s: Double, v: Double) {
    let mx = max(r, max(g, b))
    let mn = min(r, min(g, b))
    let d = mx - mn
    var h = 0.0
    if d > 1e-6 {
        if mx == r {
            h = ((g - b) / d).truncatingRemainder(dividingBy: 6.0)
        } else if mx == g {
            h = ((b - r) / d) + 2.0
        } else {
            h = ((r - g) / d) + 4.0
        }
        h *= 60.0
        if h < 0 { h += 360.0 }
    }
    let s = mx > 1e-6 ? (d / mx) : 0.0
    return (h, s, mx)
}

private func loadRGBA(_ path: String) -> (pixels: [UInt8], width: Int, height: Int)? {
    guard let img = NSImage(contentsOfFile: path),
          let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        return nil
    }
    let w = cg.width
    let h = cg.height
    var data = [UInt8](repeating: 0, count: w * h * 4)
    let cs = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    guard let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info) else {
        return nil
    }
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    return (data, w, h)
}

private func savePNG(pixels: [UInt8], width: Int, height: Int, path: String) -> Bool {
    var mutable = pixels
    let cs = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    guard let ctx = CGContext(data: &mutable, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: cs, bitmapInfo: info),
          let cg = ctx.makeImage() else {
        return false
    }
    let rep = NSBitmapImageRep(cgImage: cg)
    guard let png = rep.representation(using: .png, properties: [:]) else { return false }
    do {
        try png.write(to: URL(fileURLWithPath: path))
        return true
    } catch {
        return false
    }
}

private func chromaKeyAndTrim(inputPath: String, outputPath: String, targetW: Int, targetH: Int) {
    guard let loaded = loadRGBA(inputPath) else {
        fputs("Failed to load \(inputPath)\n", stderr)
        exit(1)
    }
    let w = loaded.width
    let h = loaded.height
    var px = loaded.pixels

    // Pass 1: Sample dominant background color from the 4 corners
    let sampleCoords = [(4, 4), (w - 5, 4), (4, h - 5), (w - 5, h - 5)]
    var br = 0.0, bg = 0.0, bb = 0.0
    for (sx, sy) in sampleCoords {
        let i = (sy * w + sx) * 4
        br += Double(px[i]) / 255.0
        bg += Double(px[i + 1]) / 255.0
        bb += Double(px[i + 2]) / 255.0
    }
    br /= 4.0; bg /= 4.0; bb /= 4.0
    let bgHSV = rgbToHSV(r: br, g: bg, b: bb)

    // Pass 2: Soft HSV chroma-key + flood-fill aware green removal + despill
    var isGreenBg = [Bool](repeating: false, count: w * h)
    var outAlpha = [Double](repeating: 1.0, count: w * h)

    for y in 0..<h {
        for x in 0..<w {
            let idx = y * w + x
            let i = idx * 4
            let r = Double(px[i]) / 255.0
            let g = Double(px[i + 1]) / 255.0
            let b = Double(px[i + 2]) / 255.0
            let (hue, sat, val) = rgbToHSV(r: r, g: g, b: b)

            var hueDiff = abs(hue - bgHSV.h)
            if hueDiff > 180.0 { hueDiff = 360.0 - hueDiff }
            let greenExcess = g - max(r, b)

            // Strong chroma-green background match
            if hueDiff < 42.0 && sat > 0.38 && val > 0.25 && greenExcess > 0.14 {
                isGreenBg[idx] = true
                outAlpha[idx] = 0.0
            } else if hueDiff < 50.0 && greenExcess > 0.03 {
                // Soft edge feather + despill
                let fade = max(0.0, min(1.0, 1.0 - (greenExcess - 0.03) / 0.13))
                outAlpha[idx] = fade
                let maxRB = max(r, b)
                if g > maxRB {
                    px[i + 1] = UInt8(max(0, min(255, Int((maxRB * 255.0).rounded()))))
                }
            } else if g > max(r, b) + 0.02 {
                // Gentle spill suppression on white hair/edges near green
                let maxRB = max(r, b)
                let clamped = maxRB + (g - maxRB) * 0.18
                px[i + 1] = UInt8(max(0, min(255, Int((clamped * 255.0).rounded()))))
            }
        }
    }

    // Apply alpha & premultiply + compute tight opaque bounding box
    var minX = w, maxX = 0, minY = h, maxY = 0
    for y in 0..<h {
        for x in 0..<w {
            let idx = y * w + x
            let i = idx * 4
            let a = isGreenBg[idx] ? 0.0 : outAlpha[idx]
            if a < 0.08 {
                px[i] = 0; px[i + 1] = 0; px[i + 2] = 0; px[i + 3] = 0
            } else {
                px[i] = UInt8(max(0, min(255, Int((Double(px[i]) * a).rounded()))))
                px[i + 1] = UInt8(max(0, min(255, Int((Double(px[i + 1]) * a).rounded()))))
                px[i + 2] = UInt8(max(0, min(255, Int((Double(px[i + 2]) * a).rounded()))))
                px[i + 3] = UInt8(max(0, min(255, Int((a * 255.0).rounded()))))
                if a > 0.35 {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
            }
        }
    }

    guard maxX > minX, maxY > minY else {
        fputs("No foreground pixels found in \(inputPath)\n", stderr)
        exit(1)
    }

    // Reconstruct full CGImage of keyed pixels, crop tightly, and center inside targetW x targetH (aligned near bottom)
    let cs = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    guard let srcCtx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info),
          let fullCG = srcCtx.makeImage() else {
        exit(1)
    }

    let cropRect = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    guard let cropped = fullCG.cropping(to: cropRect) else { exit(1) }

    var outData = [UInt8](repeating: 0, count: targetW * targetH * 4)
    guard let dstCtx = CGContext(data: &outData, width: targetW, height: targetH, bitsPerComponent: 8, bytesPerRow: targetW * 4, space: cs, bitmapInfo: info) else {
        exit(1)
    }
    dstCtx.interpolationQuality = .high

    let padX = CGFloat(targetW) * 0.05
    let padTop = CGFloat(targetH) * 0.04
    let padBot = CGFloat(targetH) * 0.03
    let availW = CGFloat(targetW) - padX * 2
    let availH = CGFloat(targetH) - padTop - padBot
    let scale = min(availW / cropRect.width, availH / cropRect.height)
    let drawW = cropRect.width * scale
    let drawH = cropRect.height * scale
    let drawX = (CGFloat(targetW) - drawW) / 2.0
    let drawY = padBot // bottom-aligned so idle/alert feet never jump!
    dstCtx.draw(cropped, in: CGRect(x: drawX, y: drawY, width: drawW, height: drawH))

    if savePNG(pixels: outData, width: targetW, height: targetH, path: outputPath) {
        print("Processed \(outputPath) (\(targetW)x\(targetH), crop=\(Int(cropRect.width))x\(Int(cropRect.height)))")
    } else {
        fputs("Failed to save \(outputPath)\n", stderr)
        exit(1)
    }
}

private func renderQA(idlePath: String, alertPath: String, outPath: String) {
    let w = 1100
    let h = 760
    let cs = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info) else {
        exit(1)
    }

    // Dark desktop background matching user's reference screenshot
    ctx.setFillColor(CGColor(red: 0.06, green: 0.09, blue: 0.14, alpha: 1.0))
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

    // Draw subtle grid lines to verify transparency
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.07))
    ctx.setLineWidth(1)
    for x in stride(from: 0, to: w, by: 40) {
        ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: h))
    }
    for y in stride(from: 0, to: h, by: 40) {
        ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: w, y: y))
    }
    ctx.strokePath()

    if let idleImg = NSImage(contentsOfFile: idlePath)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
        ctx.draw(idleImg, in: CGRect(x: 60, y: 40, width: 420, height: 525))
    }
    if let alertImg = NSImage(contentsOfFile: alertPath)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
        ctx.draw(alertImg, in: CGRect(x: 590, y: 40, width: 420, height: 525))
    }

    // Simulated bright orange pill above alert sprite
    let pillRect = CGRect(x: 560, y: 585, width: 480, height: 84)
    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 42, cornerHeight: 42, transform: nil)
    ctx.saveGState()
    ctx.addPath(pillPath)
    ctx.clip()
    let gradColors = [
        CGColor(red: 1.0, green: 0.66, blue: 0.15, alpha: 1.0),
        CGColor(red: 0.92, green: 0.35, blue: 0.05, alpha: 1.0)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: gradColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: pillRect.maxY), end: CGPoint(x: 0, y: pillRect.minY), options: [])
    }
    ctx.restoreGState()
    ctx.addPath(pillPath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.45))
    ctx.setLineWidth(2)
    ctx.strokePath()

    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let text = "⏸ AI 等你授权: Finding My T" as NSString
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 29, weight: .bold),
        .foregroundColor: NSColor.white
    ]
    let sz = text.size(withAttributes: attrs)
    text.draw(at: CGPoint(x: pillRect.midX - sz.width / 2, y: pillRect.midY - sz.height / 2), withAttributes: attrs)
    NSGraphicsContext.restoreGraphicsState()

    guard let cgOut = ctx.makeImage() else { exit(1) }
    let rep = NSBitmapImageRep(cgImage: cgOut)
    guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
    try! png.write(to: URL(fileURLWithPath: outPath))
    print("Generated QA composite: \(outPath)")
}

let args = Array(CommandLine.arguments.dropFirst())
if args.first == "--qa", args.count >= 4 {
    renderQA(idlePath: args[1], alertPath: args[2], outPath: args[3])
} else if args.count >= 2 {
    let tw = args.count >= 3 ? (Int(args[2]) ?? 512) : 512
    let th = args.count >= 4 ? (Int(args[3]) ?? 640) : 640
    chromaKeyAndTrim(inputPath: args[0], outputPath: args[1], targetW: tw, targetH: th)
} else {
    fputs("Usage: process_sprites <in> <out> [w] [h] | --qa <idle> <alert> <out>\n", stderr)
    exit(1)
}
