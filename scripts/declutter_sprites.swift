import AppKit
import CoreGraphics
import Foundation

// Usage: declutter_sprites <input.png> <output.png> <idle|alert>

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

private func hsvToRGB(h: Double, s: Double, v: Double) -> (r: Double, g: Double, b: Double) {
    let c = v * s
    let hh = (h.truncatingRemainder(dividingBy: 360.0) + 360.0).truncatingRemainder(dividingBy: 360.0) / 60.0
    let x = c * (1.0 - abs(hh.truncatingRemainder(dividingBy: 2.0) - 1.0))
    var r1 = 0.0, g1 = 0.0, b1 = 0.0
    if hh < 1 { r1 = c; g1 = x }
    else if hh < 2 { r1 = x; g1 = c }
    else if hh < 3 { g1 = c; b1 = x }
    else if hh < 4 { g1 = x; b1 = c }
    else if hh < 5 { r1 = x; b1 = c }
    else { r1 = c; b1 = x }
    let m = v - c
    return (r1 + m, g1 + m, b1 + m)
}

private func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
    a + (b - a) * t
}

private func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
    max(lo, min(hi, v))
}

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 3 else {
    fputs("Usage: declutter_sprites <input.png> <output.png> <idle|alert>\n", stderr)
    exit(1)
}

let inputPath = args[0]
let outputPath = args[1]
let mode = args[2]
guard mode == "idle" || mode == "alert" else {
    fputs("Mode must be 'idle' or 'alert'\n", stderr)
    exit(1)
}

guard let img = NSImage(contentsOfFile: inputPath),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fputs("Failed to load \(inputPath)\n", stderr)
    exit(1)
}

let w = cg.width
let h = cg.height
var px = [UInt8](repeating: 0, count: w * h * 4)
let cs = CGColorSpaceCreateDeviceRGB()
let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info) else {
    fputs("Failed to create CGContext\n", stderr)
    exit(1)
}
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

let visorGlassR = 0.075, visorGlassG = 0.095, visorGlassB = 0.130
let rimR = 0.11, rimG = 0.16, rimB = 0.23
let hexCX = 309.5, hexCY = 377.2

var visorBracketsCleaned = 0
var armorAnodized = 0
var flameCleared = 0

for y in 0..<h {
    for x in 0..<w {
        let i = (y * w + x) * 4
        var a = Double(px[i + 3]) / 255.0
        if a <= 0.004 {
            px[i] = 0; px[i + 1] = 0; px[i + 2] = 0; px[i + 3] = 0
            continue
        }

        // Un-premultiply RGB
        var r = clamp(Double(px[i]) / 255.0 / a, 0.0, 1.0)
        var g = clamp(Double(px[i + 1]) / 255.0 / a, 0.0, 1.0)
        var b = clamp(Double(px[i + 2]) / 255.0 / a, 0.0, 1.0)

        let inVisor = (x >= 200 && x <= 420 && y >= 152 && y <= 272)
        let (hue, sat, val) = rgbToHSV(r: r, g: g, b: b)

        // Transform A: Clean visor pink/coral HUD reticle corner brackets into dark glass
        if inVisor {
            let isBracketHue: Bool
            if mode == "idle" {
                isBracketHue = (hue >= 270.0 || hue <= 25.0)
            } else {
                isBracketHue = (hue >= 325.0 || hue <= 14.0)
            }
            if isBracketHue && sat > 0.14 {
                let t = clamp((sat - 0.14) / 0.22, 0.0, 1.0)
                r = lerp(r, visorGlassR, t)
                g = lerp(g, visorGlassG, t)
                b = lerp(b, visorGlassB, t)
                visorBracketsCleaned += 1
            }
        } else {
            // Transform B: Anodize saturated clutter outside visor & chest hex core to brushed titanium-silver
            // Preserve Zone 2: Central hexagonal chest core (strictly below collar sliver at y=354)
            let dist = hypot(Double(x) - hexCX, Double(y) - hexCY)
            let keep: Double
            if y < 354 {
                keep = 0.0
            } else if dist <= 26.0 {
                keep = 1.0
            } else if dist <= 29.0 {
                keep = clamp((29.0 - dist) / 3.0, 0.0, 1.0)
            } else {
                keep = 0.0
            }

            if keep < 1.0 && sat > 0.10 {
                let targetS = min(sat, 0.09 + 0.04 * (1.0 - val))
                let targetV = min(0.92, val * 0.88 + 0.04)
                let silver = hsvToRGB(h: 212.0, s: targetS, v: targetV)
                let wBlend = (1.0 - keep) * clamp((sat - 0.10) / 0.12, 0.0, 1.0)
                r = lerp(r, silver.r, wBlend)
                g = lerp(g, silver.g, wBlend)
                b = lerp(b, silver.b, wBlend)
                armorAnodized += 1
            }
        }

        // Transform C: Detach bottom jagged plasma flame & close thruster nozzle rim cleanly
        if y == 540 || y == 541 {
            if a > 0.2 {
                let t = (y == 540) ? 0.55 : 0.90
                r = lerp(r, rimR, t)
                g = lerp(g, rimG, t)
                b = lerp(b, rimB, t)
            }
        } else if y == 542 {
            a *= 0.35
            r = rimR; g = rimG; b = rimB
        } else if y >= 543 {
            r = 0; g = 0; b = 0; a = 0
            flameCleared += 1
        }

        // Re-premultiply
        px[i] = UInt8(clamp((r * a * 255.0).rounded(), 0.0, 255.0))
        px[i + 1] = UInt8(clamp((g * a * 255.0).rounded(), 0.0, 255.0))
        px[i + 2] = UInt8(clamp((b * a * 255.0).rounded(), 0.0, 255.0))
        px[i + 3] = UInt8(clamp((a * 255.0).rounded(), 0.0, 255.0))
    }
}

// Compute opaque vertical bounds and re-seat bottom at y = h - 22 (padBot = 22)
var minY = h, maxY = 0
for y in 0..<h {
    for x in 0..<w {
        let a = px[(y * w + x) * 4 + 3]
        if a > 20 {
            if y < minY { minY = y }
            if y > maxY { maxY = y }
        }
    }
}

var outPx = [UInt8](repeating: 0, count: w * h * 4)
let padBot = 22
let targetMaxY = h - 1 - padBot
let shiftY = maxY > minY ? (targetMaxY - maxY) : 0

for y in 0..<h {
    let dstY = y + shiftY
    if dstY < 0 || dstY >= h { continue }
    let srcRow = y * w * 4
    let dstRow = dstY * w * 4
    outPx.replaceSubrange(dstRow..<(dstRow + w * 4), with: px[srcRow..<(srcRow + w * 4)])
}

guard let outCtx = CGContext(data: &outPx, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info),
      let outCG = outCtx.makeImage(),
      let pngData = NSBitmapImageRep(cgImage: outCG).representation(using: .png, properties: [:]) else {
    fputs("Failed to encode output PNG\n", stderr)
    exit(1)
}

do {
    try pngData.write(to: URL(fileURLWithPath: outputPath))
    print("Decluttered \(outputPath) [\(mode)] brackets=\(visorBracketsCleaned) anodized=\(armorAnodized) flameCleared=\(flameCleared) shiftY=\(shiftY)")
} catch {
    fputs("Failed to write \(outputPath): \(error)\n", stderr)
    exit(1)
}
