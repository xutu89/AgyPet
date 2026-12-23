import AppKit
import CoreGraphics
import Foundation

// Usage: swiftc -O Sources/Core/WeatherService.swift Sources/App/WeatherSkinRenderer.swift scripts/qa_weather_skins.swift -o build/qa_weather_skins && ./build/qa_weather_skins

@main
struct QAWeatherSkins {
    static func main() {
let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
guard let idleBase = NSImage(contentsOfFile: cwd.appendingPathComponent("Resources/pet_idle.png").path),
      let alertBase = NSImage(contentsOfFile: cwd.appendingPathComponent("Resources/pet_alert.png").path),
      let renderer = WeatherSkinRenderer(idleBase: idleBase, alertBase: alertBase) else {
    fputs("Failed to initialize WeatherSkinRenderer\n", stderr)
    exit(1)
}

let W = 1280, H = 560
let cs = CGColorSpaceCreateDeviceRGB()
let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
guard let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: cs, bitmapInfo: info) else {
    exit(1)
}

// Dark slate gradient backdrop
let bgColors = [
    CGColor(red: 0.055, green: 0.075, blue: 0.115, alpha: 1.0),
    CGColor(red: 0.035, green: 0.048, blue: 0.078, alpha: 1.0)
] as CFArray
if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: H), end: CGPoint(x: W, y: 0), options: [])
}

func drawText(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color]
    let ns = text as NSString
    let sz = ns.size(withAttributes: attrs)
    ns.draw(at: CGPoint(x: x - sz.width / 2, y: y), withAttributes: attrs)
    NSGraphicsContext.restoreGraphicsState()
}

drawText("AgyPet · 5 款天气自适应皮肤", x: CGFloat(W) / 2, y: CGFloat(H) - 52, size: 28, weight: .bold, color: NSColor(white: 0.96, alpha: 1))
drawText("实时跟随天气阳极氧化换色 · 手动锁定皮肤时零网络请求", x: CGFloat(W) / 2, y: CGFloat(H) - 80, size: 14, weight: .medium, color: NSColor(red: 0.62, green: 0.72, blue: 0.86, alpha: 0.9))

let cardW: CGFloat = 224
let cardH: CGFloat = 390
let gap: CGFloat = 18
let startX = (CGFloat(W) - (cardW * 5 + gap * 4)) / 2
let cardY: CGFloat = 56

let glowColors: [WeatherSkin: (CGFloat, CGFloat, CGFloat)] = [
    .sunny: (1.0, 0.74, 0.14),
    .cloudy: (0.15, 0.82, 0.98),
    .rainy: (0.08, 0.64, 1.0),
    .snowy: (0.18, 0.90, 0.84),
    .stormy: (0.64, 0.46, 1.0)
]

let weatherConds: [WeatherSkin: String] = [
    .sunny: "晴朗 · 暖金护甲",
    .cloudy: "多云 · 经典陶瓷白",
    .rainy: "降雨 · 冰川蓝 + 护盾",
    .snowy: "降雪/严寒 · 霜晶青",
    .stormy: "雷暴/大风 · 星河紫"
]

for (idx, skin) in WeatherSkin.allCases.enumerated() {
    let x = startX + CGFloat(idx) * (cardW + gap)
    let rect = CGRect(x: x, y: cardY, width: cardW, height: cardH)
    let col = glowColors[skin]!
    let path = CGPath(roundedRect: rect, cornerWidth: 18, cornerHeight: 18, transform: nil)
    ctx.addPath(path)
    ctx.setFillColor(CGColor(red: 0.08, green: 0.105, blue: 0.16, alpha: 0.88))
    ctx.fillPath()
    ctx.addPath(path)
    ctx.setStrokeColor(CGColor(red: col.0, green: col.1, blue: col.2, alpha: 0.45))
    ctx.setLineWidth(1.5)
    ctx.strokePath()

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let glowArr = [
        CGColor(red: col.0, green: col.1, blue: col.2, alpha: 0.20),
        CGColor(red: col.0, green: col.1, blue: col.2, alpha: 0.0)
    ] as CFArray
    if let g = CGGradient(colorsSpace: cs, colors: glowArr, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: rect.midX, y: rect.minY + 230), startRadius: 0, endCenter: CGPoint(x: rect.midX, y: rect.minY + 230), endRadius: 120, options: [])
    }
    ctx.restoreGState()

    if let pair = renderer.pairs[skin] {
        if let idleCG = pair.idle.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            ctx.draw(idleCG, in: CGRect(x: rect.midX - 88, y: rect.minY + 195, width: 176, height: 182))
        }
        if let waveCG = pair.wave.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            ctx.draw(waveCG, in: CGRect(x: rect.midX - 66, y: rect.minY + 62, width: 132, height: 136))
        }
    }

    drawText("\(skin.emoji) \(skin.shortName)", x: rect.midX, y: rect.minY + 34, size: 15, weight: .bold, color: NSColor(white: 0.96, alpha: 1))
    drawText(weatherConds[skin]!, x: rect.midX, y: rect.minY + 14, size: 11.5, weight: .medium, color: NSColor(red: 0.68, green: 0.76, blue: 0.88, alpha: 0.88))
}

guard let outCG = ctx.makeImage(),
      let png = NSBitmapImageRep(cgImage: outCG).representation(using: .png, properties: [:]) else {
    exit(1)
}
let outBuild = cwd.appendingPathComponent("build/qa_weather_skins.png")
let outDocs = cwd.appendingPathComponent("docs/screenshots/weather_skins.png")
try! png.write(to: outBuild)
try! png.write(to: outDocs)
print("Generated \(outBuild.path) and \(outDocs.path)")
    }
}
