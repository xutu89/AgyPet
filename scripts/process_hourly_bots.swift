import AppKit
import CoreGraphics
import Foundation

struct RGB {
    let r: Double
    let g: Double
    let b: Double
}

func dist(_ a: RGB, _ b: RGB) -> Double {
    let dr = a.r - b.r
    let dg = a.g - b.g
    let db = a.b - b.b
    return sqrt(dr * dr + dg * dg + db * db)
}

func processImage(inputPath: String, outputPath: String, cleanInnerHoles: Bool = false, canvasSize: Int = 384, maxContent: Int = 344) -> Bool {
    guard let img = NSImage(contentsOfFile: inputPath),
          let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        print("Failed to load: \(inputPath)")
        return false
    }

    let w = cg.width
    let h = cg.height
    var px = [UInt8](repeating: 0, count: w * h * 4)
    let cs = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info) else {
        return false
    }
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

    func sample(_ x: Int, _ y: Int) -> RGB {
        let i = (y * w + x) * 4
        return RGB(r: Double(px[i]) / 255.0, g: Double(px[i + 1]) / 255.0, b: Double(px[i + 2]) / 255.0)
    }

    // Estimate background color from 4 corners
    let corners = [
        sample(6, 6),
        sample(w - 7, 6),
        sample(6, h - 7),
        sample(w - 7, h - 7)
    ]
    let bg = RGB(
        r: corners.map(\.r).reduce(0, +) / 4.0,
        g: corners.map(\.g).reduce(0, +) / 4.0,
        b: corners.map(\.b).reduce(0, +) / 4.0
    )
    let isGreenKey = bg.g > bg.r + 0.15 && bg.g > bg.b + 0.15
    let isMagentaKey = bg.r > bg.g + 0.15 && bg.b > bg.g + 0.15

    // Flood fill from outer edges to mark connected background pixels
    let total = w * h
    var isBg = [Bool](repeating: false, count: total)
    var queue = [Int]()
    queue.reserveCapacity(w * 4)

    let tolHard = 0.28
    let tolChroma = 0.42

    func matchesBg(_ idx: Int) -> Bool {
        let i = idx * 4
        let c = RGB(r: Double(px[i]) / 255.0, g: Double(px[i + 1]) / 255.0, b: Double(px[i + 2]) / 255.0)
        if dist(c, bg) < tolHard { return true }
        if isGreenKey && c.g > max(c.r, c.b) + 0.20 && dist(c, bg) < tolChroma { return true }
        if isMagentaKey && min(c.r, c.b) > c.g + 0.20 && dist(c, bg) < tolChroma { return true }
        return false
    }

    func pushIfBg(_ x: Int, _ y: Int) {
        let idx = y * w + x
        if !isBg[idx] && matchesBg(idx) {
            isBg[idx] = true
            queue.append(idx)
        }
    }

    for x in 0..<w {
        pushIfBg(x, 0)
        pushIfBg(x, h - 1)
    }
    for y in 0..<h {
        pushIfBg(0, y)
        pushIfBg(w - 1, y)
    }

    var head = 0
    while head < queue.count {
        let cur = queue[head]
        head += 1
        let cx = cur % w
        let cy = cur / w
        if cx > 0 { pushIfBg(cx - 1, cy) }
        if cx + 1 < w { pushIfBg(cx + 1, cy) }
        if cy > 0 { pushIfBg(cx, cy - 1) }
        if cy + 1 < h { pushIfBg(cx, cy + 1) }
    }

    // Remove enclosed green/magenta background holes (e.g. inside orbital rings, handles, gaps)
    if cleanInnerHoles {
        for idx in 0..<total where !isBg[idx] {
            let i = idx * 4
            let c = RGB(r: Double(px[i]) / 255.0, g: Double(px[i + 1]) / 255.0, b: Double(px[i + 2]) / 255.0)
            if isGreenKey && c.g > max(c.r, c.b) + 0.24 && c.g > 0.32 && c.r < 0.45 && c.b < 0.45 {
                isBg[idx] = true
            } else if isMagentaKey && min(c.r, c.b) > c.g + 0.26 && c.g < 0.35 {
                isBg[idx] = true
            }
        }
    }

    // Apply alpha + soft edge feathering + chroma despill
    var minX = w, minY = h, maxX = 0, maxY = 0
    for y in 0..<h {
        for x in 0..<w {
            let idx = y * w + x
            let i = idx * 4
            if isBg[idx] {
                px[i] = 0; px[i + 1] = 0; px[i + 2] = 0; px[i + 3] = 0
                continue
            }

            // Check if adjacent to background
            let touchesBg = (x > 0 && isBg[idx - 1])
                || (x + 1 < w && isBg[idx + 1])
                || (y > 0 && isBg[idx - w])
                || (y + 1 < h && isBg[idx + w])

            var r = Double(px[i]) / 255.0
            var g = Double(px[i + 1]) / 255.0
            var b = Double(px[i + 2]) / 255.0
            var a = 1.0

            // Despill strong chroma contamination on foreground pixels touching bg
            if isGreenKey && g > max(r, b) {
                let spill = g - max(r, b)
                if touchesBg {
                    a = max(0.0, min(1.0, 1.0 - spill * 1.9))
                }
                g = max(r, b) + spill * (touchesBg ? 0.08 : 0.35)
            } else if isMagentaKey && min(r, b) > g {
                let spill = min(r, b) - g
                if touchesBg {
                    a = max(0.0, min(1.0, 1.0 - spill * 1.9))
                }
                let avg = (r + b) * 0.5
                if touchesBg {
                    r = min(r, g + (r - g) * 0.35)
                    b = min(b, g + (b - g) * 0.35)
                } else if avg > g + 0.18 {
                    r = min(r, g + (r - g) * 0.65)
                    b = min(b, g + (b - g) * 0.65)
                }
            }

            if a < 0.06 {
                px[i] = 0; px[i + 1] = 0; px[i + 2] = 0; px[i + 3] = 0
                continue
            }

            px[i] = UInt8(max(0, min(255, (r * a * 255.0).rounded())))
            px[i + 1] = UInt8(max(0, min(255, (g * a * 255.0).rounded())))
            px[i + 2] = UInt8(max(0, min(255, (b * a * 255.0).rounded())))
            px[i + 3] = UInt8(max(0, min(255, (a * 255.0).rounded())))

            if a > 0.2 {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
    }

    guard let cutCG = ctx.makeImage(), maxX > minX, maxY > minY else {
        print("Empty foreground: \(inputPath)")
        return false
    }

    let cropRect = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    guard let cropped = cutCG.cropping(to: cropRect) else { return false }

    // Fit cleanly into canvasSize x canvasSize with margin
    let cw = Double(cropped.width)
    let ch = Double(cropped.height)
    let scale = min(Double(maxContent) / cw, Double(maxContent) / ch)
    let drawW = cw * scale
    let drawH = ch * scale
    let drawX = (Double(canvasSize) - drawW) / 2.0
    let drawY = (Double(canvasSize) - drawH) / 2.0

    guard let outCtx = CGContext(data: nil, width: canvasSize, height: canvasSize, bitsPerComponent: 8, bytesPerRow: canvasSize * 4, space: cs, bitmapInfo: info) else {
        return false
    }
    outCtx.interpolationQuality = .high
    outCtx.clear(CGRect(x: 0, y: 0, width: canvasSize, height: canvasSize))
    outCtx.draw(cropped, in: CGRect(x: drawX, y: drawY, width: drawW, height: drawH))

    guard let finalCG = outCtx.makeImage() else { return false }
    let rep = NSBitmapImageRep(cgImage: finalCG)
    guard let pngData = rep.representation(using: .png, properties: [:]) else { return false }
    try? pngData.write(to: URL(fileURLWithPath: outputPath))
    let kb = Double(pngData.count) / 1024.0
    print(String(format: "OK %@ -> %@ (%.0f KB, crop %.0fx%.0f, key=%@)",
                 URL(fileURLWithPath: inputPath).lastPathComponent,
                 URL(fileURLWithPath: outputPath).lastPathComponent,
                 kb, cw, ch,
                 isGreenKey ? "green" : (isMagentaKey ? "magenta" : "other")))
    return true
}

func makePreviewSheet(dir: String, outPath: String, hours: [String]) {
    let cols = 4
    let rows = (hours.count + cols - 1) / cols
    let cell = 220
    let W = cols * cell
    let H = rows * cell
    let cs = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    guard let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: cs, bitmapInfo: info) else { return }
    ctx.setFillColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 1.0)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

    for (idx, hStr) in hours.enumerated() {
        let p = "\(dir)/bot_\(hStr).png"
        guard let img = NSImage(contentsOfFile: p),
              let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
        let c = idx % cols
        let r = rows - 1 - (idx / cols)
        let rect = CGRect(x: c * cell + 14, y: r * cell + 14, width: cell - 28, height: cell - 28)
        ctx.setFillColor(red: 0.16, green: 0.19, blue: 0.24, alpha: 1.0)
        ctx.fill(CGRect(x: c * cell + 4, y: r * cell + 4, width: cell - 8, height: cell - 8))
        ctx.draw(cg, in: rect)
    }

    if let sheet = ctx.makeImage() {
        let rep = NSBitmapImageRep(cgImage: sheet)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: outPath))
            print("Preview sheet saved: \(outPath)")
        }
    }
}

let artifactDir = "/Users/evan/.gemini/antigravity/brain/19db5760-420b-4e53-b7ab-af688309d38a"
let outDir = "/Users/evan/Documents/xutu89/AgyPet/Resources/hourly_bots"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

let mapping: [(String, String)] = [
    ("09", "bot_09_1798122527915.jpg"),
    ("10", "bot_10_clean_1798122559835.jpg"),
    ("11", "bot_11_1798122527916.jpg"),
    ("12", "bot_12_1798122525433.jpg"),
    ("13", "bot_13_1798122524868.jpg"),
    ("14", "bot_14_1798122624571.jpg"),
    ("15", "bot_15_1798122573687.jpg"),
    ("16", "bot_16_1798122569505.jpg"),
    ("17", "bot_17_1798122574353.jpg"),
    ("18", "bot_18_1798122568502.jpg"),
    ("19", "bot_19_1798122631287.jpg"),
    ("20", "bot_20_1798122709134.jpg")
]

let holeCleanupHours: Set<String> = ["10", "14", "18"]
for (hour, file) in mapping {
    _ = processImage(
        inputPath: "\(artifactDir)/\(file)",
        outputPath: "\(outDir)/bot_\(hour).png",
        cleanInnerHoles: holeCleanupHours.contains(hour)
    )
}
makePreviewSheet(dir: outDir, outPath: "/Users/evan/Documents/xutu89/AgyPet/build/hourly_preview.png", hours: mapping.map(\.0))
