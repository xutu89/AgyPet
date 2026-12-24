import AppKit
import CoreGraphics
import Foundation

public final class WeatherSkinRenderer {
    public struct SkinPair {
        public let idle: NSImage
        public let wave: NSImage
    }

    private struct AnodizeSpec {
        let armorHue: Double
        let armorSat: Double
        let armorValScale: Double
        let armorValLift: Double
        let ledHue: Double
        let ledSatScale: Double
    }

    private static let specs: [WeatherSkin: AnodizeSpec] = [
        .sunny: AnodizeSpec(armorHue: 40.0, armorSat: 0.22, armorValScale: 0.99, armorValLift: 0.01, ledHue: 42.0, ledSatScale: 1.05),
        .cloudy: AnodizeSpec(armorHue: 205.0, armorSat: 0.04, armorValScale: 1.0, armorValLift: 0.0, ledHue: 194.0, ledSatScale: 1.0),
        .rainy: AnodizeSpec(armorHue: 205.0, armorSat: 0.30, armorValScale: 0.95, armorValLift: 0.01, ledHue: 204.0, ledSatScale: 1.12),
        .snowy: AnodizeSpec(armorHue: 174.0, armorSat: 0.24, armorValScale: 0.98, armorValLift: 0.02, ledHue: 176.0, ledSatScale: 1.06),
        .stormy: AnodizeSpec(armorHue: 256.0, armorSat: 0.26, armorValScale: 0.94, armorValLift: 0.01, ledHue: 262.0, ledSatScale: 1.12)
    ]

    public let pairs: [WeatherSkin: SkinPair]
    public let urgentAlert: NSImage
    public let completedWave: NSImage

    public init?(idleBase: NSImage, alertBase: NSImage) {
        guard let idleCG = idleBase.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let alertCG = alertBase.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }

        self.urgentAlert = alertBase

        // Prepare happy wave base from pet_alert by dissolving the '!' warning mark inside the right visor
        guard let cleanWaveBaseCG = Self.removeExclamationMark(from: alertCG) else {
            return nil
        }

        var map: [WeatherSkin: SkinPair] = [:]
        for skin in WeatherSkin.allCases {
            if skin == .cloudy {
                // Pure ceramic-white + ice-cyan for both idle & wave
                guard let cyanWave = Self.anodize(
                    cg: cleanWaveBaseCG,
                    spec: Self.specs[.cloudy]!,
                    shiftArmor: false,
                    shiftLed: true
                ) else { return nil }
                map[skin] = SkinPair(idle: idleBase, wave: cyanWave)
            } else if let spec = Self.specs[skin] {
                guard let skinIdle = Self.anodize(cg: idleCG, spec: spec, shiftArmor: true, shiftLed: true),
                      let skinWave = Self.anodize(cg: cleanWaveBaseCG, spec: spec, shiftArmor: true, shiftLed: true) else {
                    return nil
                }
                map[skin] = SkinPair(idle: skinIdle, wave: skinWave)
            }
        }
        self.pairs = map

        let doneSpec = AnodizeSpec(armorHue: 158.0, armorSat: 0.08, armorValScale: 0.99, armorValLift: 0.01, ledHue: 156.0, ledSatScale: 1.08)
        self.completedWave = Self.anodize(cg: cleanWaveBaseCG, spec: doneSpec, shiftArmor: false, shiftLed: true) ?? alertBase
    }

    /// Lazily renders ONLY 1 requested classic armor skin so idle RAM never holds all 5x2 bitmaps at once.
    public static func renderSingleSkin(_ skin: WeatherSkin, idleBase: NSImage, alertBase: NSImage) -> SkinPair? {
        guard let idleCG = idleBase.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let alertCG = alertBase.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let cleanWaveBaseCG = removeExclamationMark(from: alertCG),
              let spec = specs[skin] else {
            return nil
        }
        if skin == .cloudy {
            guard let cyanWave = anodize(cg: cleanWaveBaseCG, spec: spec, shiftArmor: false, shiftLed: true) else {
                return nil
            }
            return SkinPair(idle: idleBase, wave: cyanWave)
        }
        guard let skinIdle = anodize(cg: idleCG, spec: spec, shiftArmor: true, shiftLed: true),
              let skinWave = anodize(cg: cleanWaveBaseCG, spec: spec, shiftArmor: true, shiftLed: true) else {
            return nil
        }
        return SkinPair(idle: skinIdle, wave: skinWave)
    }

    public static func renderCompletedWave(alertBase: NSImage) -> NSImage? {
        guard let alertCG = alertBase.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let cleanWaveBaseCG = removeExclamationMark(from: alertCG) else {
            return nil
        }
        let doneSpec = AnodizeSpec(armorHue: 158.0, armorSat: 0.08, armorValScale: 0.99, armorValLift: 0.01, ledHue: 156.0, ledSatScale: 1.08)
        return anodize(cg: cleanWaveBaseCG, spec: doneSpec, shiftArmor: false, shiftLed: true)
    }

    private static func rgbToHSV(r: Double, g: Double, b: Double) -> (h: Double, s: Double, v: Double) {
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

    private static func hsvToRGB(h: Double, s: Double, v: Double) -> (r: Double, g: Double, b: Double) {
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

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        max(lo, min(hi, v))
    }

    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }

    private static func removeExclamationMark(from cg: CGImage) -> CGImage? {
        let w = cg.width
        let h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info) else {
            return nil
        }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

        let glassR = 0.075, glassG = 0.095, glassB = 0.130
        // Proportional visor gap region based on the 620x640 reference sprite (x: 360...388, y: 236...332)
        let xStart = max(0, min(w - 1, Int((Double(w) * (360.0 / 620.0)).rounded())))
        let xEnd = max(xStart, min(w - 1, Int((Double(w) * (388.0 / 620.0)).rounded())))
        let yStart = max(0, min(h - 1, Int((Double(h) * (236.0 / 640.0)).rounded())))
        let yEnd = max(yStart, min(h - 1, Int((Double(h) * (332.0 / 640.0)).rounded())))
        for y in yStart...yEnd {
            for x in xStart...xEnd {
                let i = (y * w + x) * 4
                let a = Double(px[i + 3]) / 255.0
                if a <= 0.01 { continue }
                let r = clamp(Double(px[i]) / 255.0 / a, 0.0, 1.0)
                let g = clamp(Double(px[i + 1]) / 255.0 / a, 0.0, 1.0)
                let b = clamp(Double(px[i + 2]) / 255.0 / a, 0.0, 1.0)
                let (_, s, v) = rgbToHSV(r: r, g: g, b: b)
                if s > 0.14 || v > 0.25 {
                    let t = clamp(max((s - 0.14) / 0.20, (v - 0.25) / 0.20), 0.0, 1.0)
                    let nr = lerp(r, glassR, t)
                    let ng = lerp(g, glassG, t)
                    let nb = lerp(b, glassB, t)
                    px[i] = UInt8(clamp((nr * a * 255.0).rounded(), 0, 255))
                    px[i + 1] = UInt8(clamp((ng * a * 255.0).rounded(), 0, 255))
                    px[i + 2] = UInt8(clamp((nb * a * 255.0).rounded(), 0, 255))
                }
            }
        }
        return ctx.makeImage()
    }

    private static func anodize(cg: CGImage, spec: AnodizeSpec, shiftArmor: Bool, shiftLed: Bool) -> NSImage? {
        let w = cg.width
        let h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info) else {
            return nil
        }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

        for y in 0..<h {
            for x in 0..<w {
                let i = (y * w + x) * 4
                let a = Double(px[i + 3]) / 255.0
                if a <= 0.004 { continue }

                var r = clamp(Double(px[i]) / 255.0 / a, 0.0, 1.0)
                var g = clamp(Double(px[i + 1]) / 255.0 / a, 0.0, 1.0)
                var b = clamp(Double(px[i + 2]) / 255.0 / a, 0.0, 1.0)
                let (_, s, v) = rgbToHSV(r: r, g: g, b: b)

                if shiftLed && s >= 0.24 && v >= 0.32 {
                    let isHotCore = (v > 0.92 && s < 0.45)
                    let targetS = isHotCore ? s : min(1.0, s * spec.ledSatScale)
                    let led = hsvToRGB(h: spec.ledHue, s: targetS, v: v)
                    let blend = clamp((s - 0.24) / 0.14, 0.0, 1.0)
                    r = lerp(r, led.r, blend)
                    g = lerp(g, led.g, blend)
                    b = lerp(b, led.b, blend)
                } else if shiftArmor && s < 0.24 && v > 0.34 {
                    let targetS = clamp(spec.armorSat * (1.18 - 0.55 * v), 0.03, 0.34)
                    let targetV = clamp(v * spec.armorValScale + spec.armorValLift, 0.35, 0.99)
                    let coat = hsvToRGB(h: spec.armorHue, s: targetS, v: targetV)
                    let blend = clamp((v - 0.34) / 0.18, 0.0, 1.0) * clamp((0.24 - s) / 0.08, 0.0, 1.0)
                    r = lerp(r, coat.r, blend)
                    g = lerp(g, coat.g, blend)
                    b = lerp(b, coat.b, blend)
                }

                px[i] = UInt8(clamp((r * a * 255.0).rounded(), 0, 255))
                px[i + 1] = UInt8(clamp((g * a * 255.0).rounded(), 0, 255))
                px[i + 2] = UInt8(clamp((b * a * 255.0).rounded(), 0, 255))
            }
        }

        guard let outCG = ctx.makeImage() else { return nil }
        return NSImage(cgImage: outCG, size: NSSize(width: w, height: h))
    }
}
