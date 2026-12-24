import SwiftUI
import AppKit

private struct SpeechPointerTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

public struct PetFloatingView: View {
    @ObservedObject var viewModel: PetViewModel

    public init(viewModel: PetViewModel) {
        self.viewModel = viewModel
    }

    private var currentSpriteImage: NSImage? {
        if case .waitingAuth = viewModel.displayMood {
            return viewModel.urgentAlertSprite
        }
        if let hourly = viewModel.activeHourlySprite {
            return hourly
        }
        if case .completed = viewModel.displayMood {
            return viewModel.completedWaveSprite
        }
        switch viewModel.activeTrick {
        case .happyWave, .sendLove, .happyDance, .cheerTripleHop:
            return viewModel.currentWaveSprite
        default:
            return viewModel.currentIdleSprite
        }
    }

    private var isWorking: Bool {
        if case .working = viewModel.displayMood { return true }
        return false
    }

    private var primaryAccent: Color {
        switch viewModel.displayMood {
        case .waitingAuth:
            return Color(red: 1.0, green: 0.52, blue: 0.10)
        case .completed:
            return Color(red: 0.16, green: 0.88, blue: 0.58)
        case .working, .idle:
            switch viewModel.activeWeatherSkin {
            case .sunny: return Color(red: 1.0, green: 0.74, blue: 0.14)
            case .cloudy: return Color(red: 0.15, green: 0.82, blue: 0.98)
            case .rainy: return Color(red: 0.08, green: 0.64, blue: 1.0)
            case .snowy: return Color(red: 0.18, green: 0.90, blue: 0.84)
            case .stormy: return Color(red: 0.64, green: 0.46, blue: 1.0)
            }
        }
    }

    private var hoverY: CGFloat {
        let phase = viewModel.floatPhase
        let baseAmp: CGFloat = viewModel.displayMood.isWaitingAuth ? 4.5 : 3.5
        let base = CGFloat(sin(phase)) * baseAmp + viewModel.hopOffset * 0.55
        let p = viewModel.trickProgress
        switch viewModel.activeTrick {
        case .doubleFlip:
            return base - CGFloat(sin(p * .pi)) * 36.0
        case .backflip, .frontflip:
            return base - CGFloat(sin(p * .pi)) * 30.0
        case .cheerTripleHop:
            return base - CGFloat(abs(sin(p * 3.0 * .pi))) * 24.0
        case .happyDance:
            return base - CGFloat(abs(sin(p * 2.0 * .pi))) * 20.0
        case .happyWave:
            return base - CGFloat(abs(sin(p * 2.0 * .pi))) * 15.0
        case .patrolGlide:
            return base + CGFloat(sin(p * 4.0 * .pi)) * 7.0
        case .sendLove:
            return base - CGFloat(abs(sin(p * 2.0 * .pi))) * 18.0
        case .rocketLaunch:
            if p < 0.22 {
                return base + CGFloat(sin((p / 0.22) * .pi)) * 10.0
            } else {
                let f = (p - 0.22) / 0.78
                return base - CGFloat(sin(f * .pi)) * 44.0
            }
        case .figureEight:
            return base - 10.0 + CGFloat(sin(p * 4.0 * .pi)) * 16.0
        case .jellySquish:
            return base + CGFloat(sin(p * 4.0 * .pi) * exp(-1.5 * p)) * 9.0
        case .bowSalute:
            return base + CGFloat(sin(p * .pi)) * 11.0
        case .tornadoSpin:
            return base - CGFloat(sin(p * .pi)) * 28.0
        case .shyPeek:
            return base + CGFloat(sin(p * .pi)) * 6.0
        case .confettiBurst:
            return base - CGFloat(sin(p * .pi)) * 32.0
        default:
            return base
        }
    }

    private var hoverX: CGFloat {
        let phase = viewModel.floatPhase
        let base = CGFloat(sin(phase * 0.5)) * 2.8
        let p = viewModel.trickProgress
        switch viewModel.activeTrick {
        case .patrolGlide:
            return base + CGFloat(sin(p * 2.0 * .pi)) * 32.0
        case .peekAround:
            return base + CGFloat(sin(p * 2.0 * .pi)) * 18.0
        case .happyDance:
            return base + CGFloat(sin(p * 2.0 * .pi)) * 18.0
        case .rocketLaunch:
            if p < 0.22 {
                return base + CGFloat(sin(p * 55.0)) * 3.8
            }
            return base
        case .figureEight:
            return base + CGFloat(sin(p * 2.0 * .pi)) * 36.0
        case .dizzyWobble:
            return base + CGFloat(sin(p * 3.0 * .pi)) * 22.0
        case .shyPeek:
            let env = sin(p * .pi)
            return base - CGFloat(pow(env, 0.65)) * 34.0
        default:
            return base
        }
    }

    private var tiltAngle: Angle {
        let base = sin(viewModel.floatPhase * 0.5) * 3.2
        let p = viewModel.trickProgress
        switch viewModel.activeTrick {
        case .doubleFlip:
            let eased = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
            return .degrees(-eased * 720.0)
        case .backflip:
            let eased = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
            return .degrees(-eased * 360.0)
        case .frontflip:
            let eased = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
            return .degrees(eased * 360.0)
        case .patrolGlide:
            return .degrees(cos(p * 2.0 * .pi) * 20.0)
        case .happyWave:
            return .degrees(base + sin(p * 6.0 * .pi) * 18.0)
        case .happyDance:
            return .degrees(sin(p * 4.0 * .pi) * 16.0)
        case .cheerTripleHop:
            return .degrees(sin(p * 3.0 * .pi) * 12.0)
        case .peekAround:
            return .degrees(base + sin(p * 2.0 * .pi) * 18.0)
        case .sleepyDoze:
            return .degrees(sin(p * .pi) * 14.0)
        case .figureEight:
            return .degrees(cos(p * 2.0 * .pi) * 22.0)
        case .dizzyWobble:
            return .degrees(sin(p * 3.0 * .pi) * 28.0)
        case .bowSalute:
            return .degrees(sin(p * .pi) * 24.0)
        case .shyPeek:
            return .degrees(-sin(p * .pi) * 22.0)
        case .confettiBurst:
            let eased = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
            return .degrees(eased * 360.0)
        default:
            return .degrees(base)
        }
    }

    private var spinYDegrees: Double {
        let p = viewModel.trickProgress
        switch viewModel.activeTrick {
        case .spin360:
            let eased = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
            return eased * 360.0
        case .tornadoSpin:
            let eased = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
            return eased * 1080.0
        default:
            return 0
        }
    }

    private var squashXY: (CGFloat, CGFloat) {
        let p = viewModel.trickProgress
        switch viewModel.activeTrick {
        case .backflip, .frontflip, .doubleFlip:
            if p < 0.14 {
                let s = CGFloat(sin(p / 0.14 * .pi))
                return (1.0 + 0.15 * s, 1.0 - 0.15 * s)
            } else if p > 0.86 {
                let s = CGFloat(sin((p - 0.86) / 0.14 * .pi))
                return (1.0 + 0.15 * s, 1.0 - 0.15 * s)
            }
        case .cheerTripleHop:
            let bounce = CGFloat(abs(sin(p * 3.0 * .pi)))
            let stretch = (bounce - 0.5) * 0.18
            return (1.0 - stretch, 1.0 + stretch)
        case .rocketLaunch:
            if p < 0.22 {
                let s = CGFloat(sin((p / 0.22) * .pi))
                return (1.0 + 0.24 * s, 1.0 - 0.22 * s)
            } else if p < 0.65 {
                let f = (p - 0.22) / 0.43
                let s = CGFloat(sin(f * .pi))
                return (1.0 - 0.14 * s, 1.0 + 0.20 * s)
            }
        case .jellySquish:
            let damp = exp(-1.5 * p)
            let wave = CGFloat(sin(p * 4.5 * .pi) * damp)
            return (1.0 + 0.32 * wave, 1.0 - 0.28 * wave)
        case .bowSalute:
            let s = CGFloat(sin(p * .pi))
            return (1.0 + 0.08 * s, 1.0 - 0.10 * s)
        case .shyPeek:
            let s = CGFloat(sin(p * .pi))
            return (1.0 - 0.16 * s, 1.0 - 0.16 * s)
        case .confettiBurst:
            let s = CGFloat(sin(p * .pi))
            return (1.0 + 0.10 * s, 1.0 + 0.10 * s)
        default:
            break
        }
        return (1.0, 1.0)
    }

    public var body: some View {
        let scale = CGFloat(viewModel.petScale)
        let (sx, sy) = squashXY
        VStack(spacing: 3 * scale) {
            ZStack(alignment: .bottom) {
                bubbleView(scale: scale)
            }
            .frame(height: 62 * scale, alignment: .bottom)

            ZStack {
                antiGravityHalo(scale: scale)
                    .offset(y: 56 * scale)

                if !viewModel.displayMood.isWaitingAuth {
                    weatherAuraOverlay(scale: scale)
                }

                particlesOverlay(scale: scale)

                Group {
                    if let img = currentSpriteImage {
                        Image(nsImage: img)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                    } else {
                        Text("🤖")
                            .font(.system(size: 46 * scale))
                    }
                }
                .frame(width: 104 * scale, height: 120 * scale)
                // Keep Gaussian shadow only on urgent alert to avoid constant offscreen blur passes at rest
                .shadow(color: viewModel.displayMood.isWaitingAuth ? primaryAccent.opacity(0.35) : .clear, radius: 5 * scale, x: 0, y: 2 * scale)
                .scaleEffect(x: sx, y: sy)
                .rotation3DEffect(.degrees(spinYDegrees), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
                .rotationEffect(tiltAngle)
                .offset(x: hoverX * scale, y: hoverY * scale)
            }
            .frame(width: 184 * scale, height: 160 * scale)
        }
        .padding(.horizontal, 6 * scale)
        .padding(.bottom, 6 * scale)
        .frame(width: 236 * scale, height: 236 * scale, alignment: .bottom)
        .background(Color.clear)
    }

    private func antiGravityHalo(scale: CGFloat) -> some View {
        let pulse = 0.5 + 0.5 * sin(viewModel.floatPhase)
        let isStunt = viewModel.activeTrick == .backflip
            || viewModel.activeTrick == .frontflip
            || viewModel.activeTrick == .doubleFlip
            || viewModel.activeTrick == .spin360
            || viewModel.activeTrick == .rocketLaunch
            || viewModel.activeTrick == .tornadoSpin
        let flare: Double = isStunt ? 0.35 : 0.0
        let outerW = (58.0 + pulse * 8.0 + flare * 12.0) * Double(scale)
        let outerH = (11.0 + pulse * 1.8) * Double(scale)
        let innerW = (34.0 + pulse * 4.0) * Double(scale)
        let innerH = (6.0 + pulse * 1.0) * Double(scale)
        let accent = primaryAccent

        let isRainy = (viewModel.activeWeatherSkin == .rainy && !viewModel.displayMood.isWaitingAuth)
        return Canvas { ctx, size in
            let cx = size.width / 2
            let cy = size.height / 2
            let ambientW = outerW * 1.22
            let ambientH = outerH * 1.55
            let ambientRect = CGRect(x: cx - ambientW / 2, y: cy - ambientH / 2, width: ambientW, height: ambientH)
            let outerRect = CGRect(x: cx - outerW / 2, y: cy - outerH / 2, width: outerW, height: outerH)
            let innerRect = CGRect(x: cx - innerW / 2, y: cy - innerH / 2, width: innerW, height: innerH)

            ctx.fill(Path(ellipseIn: ambientRect), with: .color(accent.opacity(0.20 + flare * 0.18)))
            ctx.stroke(Path(ellipseIn: outerRect), with: .color(accent.opacity(0.68 + pulse * 0.20 + flare)), lineWidth: 1.8 * scale)
            if isRainy {
                // Non-zero base offset (0.38) keeps ripple ring clearly visible even at resting floatPhase == 0
                let ripple = CGFloat((0.38 + viewModel.floatPhase * 0.35).truncatingRemainder(dividingBy: 1.0))
                let rw = (outerW + ripple * 28.0 * Double(scale))
                let rh = (outerH + ripple * 5.5 * Double(scale))
                let rRect = CGRect(x: cx - rw / 2, y: cy - rh / 2, width: rw, height: rh)
                ctx.stroke(Path(ellipseIn: rRect), with: .color(accent.opacity(Double(1.0 - ripple) * 0.58)), lineWidth: 1.3 * scale)
            }
            ctx.fill(Path(ellipseIn: innerRect), with: .color(accent.opacity(0.34 + pulse * 0.12 + flare * 0.25)))
        }
        .frame(width: 126 * scale, height: 26 * scale)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func weatherAuraOverlay(scale: CGFloat) -> some View {
        let phase = viewModel.floatPhase
        let accent = primaryAccent
        let skin = viewModel.activeWeatherSkin

        Canvas { ctx, size in
            let cx = size.width / 2
            let cy = size.height / 2
            switch skin {
            case .sunny:
                // Crisp golden corona dual-arc + mini sun emblem (clearly visible at resting phase == 0)
                let pulse = 0.58 + 0.16 * sin(phase * 0.8 + 0.6)
                var arc = Path()
                arc.addArc(center: CGPoint(x: cx, y: cy - 8 * scale), radius: 56 * scale, startAngle: .degrees(212), endAngle: .degrees(328), clockwise: false)
                ctx.stroke(arc, with: .color(accent.opacity(pulse)), style: StrokeStyle(lineWidth: 2.3 * scale, lineCap: .round))

                var innerArc = Path()
                innerArc.addArc(center: CGPoint(x: cx, y: cy - 8 * scale), radius: 50 * scale, startAngle: .degrees(228), endAngle: .degrees(312), clockwise: false)
                ctx.stroke(innerArc, with: .color(accent.opacity(0.32)), style: StrokeStyle(lineWidth: 1.2 * scale, lineCap: .round))

                let sx = cx + 44 * scale
                let sy = cy - 44 * scale
                let coreR = 4.2 * scale
                ctx.fill(Path(ellipseIn: CGRect(x: sx - coreR, y: sy - coreR, width: coreR * 2, height: coreR * 2)), with: .color(accent.opacity(0.92)))
                for ray in 0..<8 {
                    let ang = Double(ray) * (.pi / 4.0) + phase * 0.25
                    let r1 = 6.2 * scale
                    let r2 = 9.0 * scale
                    var p = Path()
                    p.move(to: CGPoint(x: sx + CGFloat(cos(ang)) * r1, y: sy + CGFloat(sin(ang)) * r1))
                    p.addLine(to: CGPoint(x: sx + CGFloat(cos(ang)) * r2, y: sy + CGFloat(sin(ang)) * r2))
                    ctx.stroke(p, with: .color(accent.opacity(0.82)), style: StrokeStyle(lineWidth: 1.3 * scale, lineCap: .round))
                }

            case .cloudy:
                // Crisp ice-cyan orbital arc + soft floating cloud emblem at upper-right
                var arc = Path()
                arc.addArc(center: CGPoint(x: cx, y: cy - 8 * scale), radius: 55 * scale, startAngle: .degrees(222), endAngle: .degrees(318), clockwise: false)
                ctx.stroke(arc, with: .color(accent.opacity(0.46)), style: StrokeStyle(lineWidth: 1.8 * scale, lineCap: .round))

                let bx = cx + 42 * scale
                let by = cy - 43 * scale
                var cloud = Path()
                cloud.addEllipse(in: CGRect(x: bx - 8 * scale, y: by - 3 * scale, width: 16 * scale, height: 7 * scale))
                cloud.addEllipse(in: CGRect(x: bx - 5 * scale, y: by - 7 * scale, width: 8 * scale, height: 8 * scale))
                cloud.addEllipse(in: CGRect(x: bx + 0.5 * scale, y: by - 5.5 * scale, width: 6.5 * scale, height: 6.5 * scale))
                ctx.fill(cloud, with: .color(Color.white.opacity(0.86)))
                ctx.stroke(cloud, with: .color(accent.opacity(0.65)), lineWidth: 1.0 * scale)

            case .rainy:
                // Energy rain-dome shield + 4 staggered rain streaks at non-zero resting phases
                var shield = Path()
                shield.addArc(center: CGPoint(x: cx, y: cy - 10 * scale), radius: 56 * scale, startAngle: .degrees(202), endAngle: .degrees(338), clockwise: false)
                ctx.stroke(shield, with: .color(accent.opacity(0.72)), style: StrokeStyle(lineWidth: 2.4 * scale, lineCap: .round))

                var shieldGlow = Path()
                shieldGlow.addArc(center: CGPoint(x: cx, y: cy - 10 * scale), radius: 52 * scale, startAngle: .degrees(212), endAngle: .degrees(328), clockwise: false)
                ctx.stroke(shieldGlow, with: .color(accent.opacity(0.26)), style: StrokeStyle(lineWidth: 3.5 * scale, lineCap: .round))

                let baseFracs: [Double] = [0.24, 0.52, 0.36, 0.68]
                let xOffsets: [CGFloat] = [-46, -18, 22, 46]
                for idx in 0..<4 {
                    let frac = (baseFracs[idx] + phase * 0.26).truncatingRemainder(dividingBy: 1.0)
                    let rx = cx + xOffsets[idx] * scale - CGFloat(frac * 8) * scale
                    let ry = cy - 58 * scale + CGFloat(frac * 88) * scale
                    var drop = Path()
                    drop.move(to: CGPoint(x: rx, y: ry))
                    drop.addLine(to: CGPoint(x: rx - 3.0 * scale, y: ry + 10.5 * scale))
                    let alpha = max(0.48, sin(frac * .pi) * 0.78)
                    ctx.stroke(drop, with: .color(accent.opacity(alpha)), style: StrokeStyle(lineWidth: 1.6 * scale, lineCap: .round))
                }

            case .snowy:
                // Frost aurora crown + 4 crisp cross-crystal snowflakes visible at resting phase == 0
                var frostArc = Path()
                frostArc.addArc(center: CGPoint(x: cx, y: cy - 8 * scale), radius: 55 * scale, startAngle: .degrees(218), endAngle: .degrees(322), clockwise: false)
                ctx.stroke(frostArc, with: .color(accent.opacity(0.52)), style: StrokeStyle(lineWidth: 1.9 * scale, lineCap: .round))

                let baseFracs: [Double] = [0.26, 0.54, 0.34, 0.66]
                let xOffsets: [CGFloat] = [-45, -20, 24, 45]
                for idx in 0..<4 {
                    let frac = (baseFracs[idx] + phase * 0.12).truncatingRemainder(dividingBy: 1.0)
                    let sx = cx + xOffsets[idx] * scale + CGFloat(sin(phase * 0.6 + Double(idx) * 1.9)) * 5 * scale
                    let sy = cy - 56 * scale + CGFloat(frac * 88) * scale
                    let arm = (3.4 + Double(idx % 2) * 1.0) * Double(scale)
                    let alpha = max(0.62, sin(frac * .pi) * 0.90)
                    for aIdx in 0..<3 {
                        let ang = Double(aIdx) * (.pi / 3.0)
                        var line = Path()
                        line.move(to: CGPoint(x: sx - CGFloat(cos(ang) * arm), y: sy - CGFloat(sin(ang) * arm)))
                        line.addLine(to: CGPoint(x: sx + CGFloat(cos(ang) * arm), y: sy + CGFloat(sin(ang) * arm)))
                        ctx.stroke(line, with: .color(Color.white.opacity(alpha)), style: StrokeStyle(lineWidth: 1.3 * scale, lineCap: .round))
                    }
                    let dotR = 1.6 * scale
                    ctx.fill(Path(ellipseIn: CGRect(x: sx - dotR, y: sy - dotR, width: dotR * 2, height: dotR * 2)), with: .color(accent.opacity(alpha)))
                }

            case .stormy:
                // Electro-violet plasma arc + crisp lightning bolt emblem + twin plasma sparks
                var plasmaArc = Path()
                plasmaArc.addArc(center: CGPoint(x: cx, y: cy - 8 * scale), radius: 56 * scale, startAngle: .degrees(214), endAngle: .degrees(326), clockwise: false)
                ctx.stroke(plasmaArc, with: .color(accent.opacity(0.64)), style: StrokeStyle(lineWidth: 2.1 * scale, lineCap: .round))

                let bx = cx + 43 * scale
                let by = cy - 44 * scale
                var bolt = Path()
                bolt.move(to: CGPoint(x: bx + 2 * scale, y: by - 8 * scale))
                bolt.addLine(to: CGPoint(x: bx - 4 * scale, y: by + 0.5 * scale))
                bolt.addLine(to: CGPoint(x: bx + 0.5 * scale, y: by + 0.5 * scale))
                bolt.addLine(to: CGPoint(x: bx - 2 * scale, y: by + 8.5 * scale))
                bolt.addLine(to: CGPoint(x: bx + 4.5 * scale, y: by - 1 * scale))
                bolt.addLine(to: CGPoint(x: bx, y: by - 1 * scale))
                bolt.closeSubpath()
                ctx.fill(bolt, with: .color(accent.opacity(0.95)))
                ctx.stroke(bolt, with: .color(Color.white.opacity(0.75)), lineWidth: 0.8 * scale)

                let spark = 0.72 + 0.25 * sin(phase * 2.8 + 0.8)
                let sp = CGRect(x: cx - 44 * scale - 3.0 * scale, y: cy - 38 * scale - 3.0 * scale, width: 6.0 * scale, height: 6.0 * scale)
                ctx.fill(Path(ellipseIn: sp), with: .color(accent.opacity(spark)))
            }
        }
        .frame(width: 150 * scale, height: 150 * scale)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func particlesOverlay(scale: CGFloat) -> some View {
        let phase = viewModel.floatPhase
        let accent = primaryAccent
        let p = viewModel.trickProgress

        ZStack {
            if isWorking {
                ForEach(0..<2, id: \.self) { idx in
                    let angle = phase * 0.90 + Double(idx) * .pi
                    let ox = CGFloat(cos(angle)) * 46 * scale
                    let oy = CGFloat(sin(angle)) * 14 * scale - 4 * scale
                    let front = sin(angle) >= 0
                    Circle()
                        .fill(accent)
                        .frame(width: (front ? 4.2 : 2.8) * scale, height: (front ? 4.2 : 2.8) * scale)
                        .opacity(front ? 0.80 : 0.35)
                        .offset(x: ox, y: oy)
                }
            }

            switch viewModel.activeTrick {
            case .doubleFlip:
                let r = CGFloat(30 + p * 28) * scale
                let op = sin(p * .pi)
                ForEach(0..<4, id: \.self) { i in
                    let ang = Double(i) * (.pi / 2.0) + p * 2.2
                    Text("◈")
                        .font(.system(size: 11 * scale, weight: .bold))
                        .foregroundColor(i % 2 == 0 ? accent : Color.white.opacity(0.85))
                        .opacity(op)
                        .offset(x: CGFloat(cos(ang)) * r, y: CGFloat(sin(ang)) * r - 14 * scale)
                }
            case .backflip, .frontflip, .spin360, .cheerTripleHop:
                let r = CGFloat(28 + p * 24) * scale
                let op = sin(p * .pi)
                ForEach(0..<4, id: \.self) { i in
                    let ang = Double(i) * (.pi / 2.0) + .pi / 4.0 + p * 1.1
                    Text("◈")
                        .font(.system(size: 10 * scale, weight: .bold))
                        .foregroundColor(i % 2 == 0 ? accent : Color.white.opacity(0.80))
                        .opacity(op)
                        .offset(x: CGFloat(cos(ang)) * r, y: CGFloat(sin(ang)) * r - 12 * scale)
                }
            case .patrolGlide:
                let trailX = CGFloat(sin(p * 2.0 * .pi)) * 22.0 * scale - CGFloat(cos(p * 2.0 * .pi)) * 28.0 * scale
                let op = sin(p * .pi)
                ForEach(0..<2, id: \.self) { i in
                    Circle()
                        .fill(accent.opacity(0.55 - Double(i) * 0.22))
                        .frame(width: (5 - i * 2).toCGFloat * scale, height: (5 - i * 2).toCGFloat * scale)
                        .opacity(op)
                        .offset(x: trailX - CGFloat(i * 6) * scale, y: 12 * scale)
                }
            case .happyWave:
                let op = sin(p * .pi)
                Text("✨")
                    .font(.system(size: 16 * scale))
                    .opacity(op)
                    .offset(x: 38 * scale, y: (-34 - p * 16) * scale)
                Text("✦")
                    .font(.system(size: 12 * scale, weight: .bold))
                    .foregroundColor(accent)
                    .opacity(op)
                    .offset(x: -36 * scale, y: (-28 - p * 12) * scale)
            case .happyDance:
                let op = sin(p * .pi)
                Text("♪")
                    .font(.system(size: 16 * scale, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.95))
                    .opacity(op)
                    .offset(x: -38 * scale, y: (-30 - p * 20) * scale)
                Text("♫")
                    .font(.system(size: 16 * scale, weight: .bold))
                    .foregroundColor(accent)
                    .opacity(op)
                    .offset(x: 40 * scale, y: (-34 - p * 18) * scale)
            case .sendLove:
                let op = sin(p * .pi)
                ForEach(0..<3, id: \.self) { i in
                    let dx = CGFloat(-24 + i * 24) * scale
                    let dy = CGFloat(-26 - p * (22 + Double(i) * 6)) * scale
                    Text("♥")
                        .font(.system(size: CGFloat(14 + (i == 1 ? 3 : 0)) * scale, weight: .bold))
                        .foregroundColor(i == 1 ? Color(red: 1.0, green: 0.36, blue: 0.54) : accent)
                        .opacity(op)
                        .offset(x: dx, y: dy)
                }
            case .peekAround:
                Text("?")
                    .font(.system(size: 13 * scale, weight: .heavy))
                    .foregroundColor(accent)
                    .opacity(sin(p * .pi))
                    .offset(x: CGFloat(sin(p * 2.0 * .pi)) * 11 * scale + 32 * scale, y: -46 * scale)
            case .sleepyDoze:
                Text("Z")
                    .font(.system(size: 12 * scale, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.75))
                    .opacity(sin(p * .pi))
                    .offset(x: 34 * scale, y: (-34 - p * 18) * scale)
                Text("z")
                    .font(.system(size: 9 * scale, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.55))
                    .opacity(sin(p * .pi))
                    .offset(x: 24 * scale, y: (-24 - p * 13) * scale)
            case .rocketLaunch:
                if p >= 0.18 {
                    let f = min(1.0, (p - 0.18) / 0.82)
                    let op = sin(f * .pi)
                    ForEach(0..<3, id: \.self) { i in
                        let dy = CGFloat(24 + i * 11) * scale + CGFloat(f * 14) * scale
                        Circle()
                            .fill(i == 0 ? Color(red: 1.0, green: 0.72, blue: 0.22) : accent)
                            .frame(width: CGFloat(10 - i * 2) * scale, height: CGFloat(10 - i * 2) * scale)
                            .opacity(op * (0.90 - Double(i) * 0.24))
                            .offset(x: CGFloat((i % 2 == 0 ? -1 : 1) * i * 2) * scale, y: dy)
                    }
                }
            case .figureEight:
                let op = sin(p * .pi)
                ForEach(0..<3, id: \.self) { i in
                    let lag = max(0, p - Double(i + 1) * 0.05)
                    let tx = CGFloat(sin(lag * 2.0 * .pi)) * 26.0 * scale
                    let ty = CGFloat(sin(lag * 4.0 * .pi)) * 12.0 * scale - 6.0 * scale
                    Circle()
                        .fill(accent.opacity(0.72 - Double(i) * 0.20))
                        .frame(width: CGFloat(7 - i * 2) * scale, height: CGFloat(7 - i * 2) * scale)
                        .opacity(op)
                        .offset(x: tx, y: ty)
                }
            case .jellySquish:
                let op = sin(p * .pi)
                Text("✦")
                    .font(.system(size: 11 * scale, weight: .bold))
                    .foregroundColor(accent)
                    .opacity(op)
                    .offset(x: (-42 - p * 10) * scale, y: -4 * scale)
                Text("✦")
                    .font(.system(size: 11 * scale, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.88))
                    .opacity(op)
                    .offset(x: (42 + p * 10) * scale, y: -4 * scale)
            case .dizzyWobble:
                let op = sin(p * .pi)
                ForEach(0..<3, id: \.self) { i in
                    let ang = p * 4.5 * .pi + Double(i) * (2.0 * .pi / 3.0)
                    Text(i == 0 ? "★" : "✦")
                        .font(.system(size: (i == 0 ? 11 : 9) * scale, weight: .bold))
                        .foregroundColor(i == 0 ? Color(red: 1.0, green: 0.80, blue: 0.22) : accent)
                        .opacity(op)
                        .offset(x: CGFloat(cos(ang)) * 30 * scale, y: (-54 + sin(ang) * 7) * scale)
                }
            case .bowSalute:
                let op = sin(p * .pi)
                Text("✦")
                    .font(.system(size: 13 * scale, weight: .bold))
                    .foregroundColor(Color(red: 1.0, green: 0.82, blue: 0.30))
                    .opacity(op)
                    .offset(x: 34 * scale, y: (-36 - p * 10) * scale)
            case .tornadoSpin:
                let op = sin(p * .pi)
                ForEach(0..<4, id: \.self) { i in
                    let ang = p * 5.0 * .pi + Double(i) * (.pi / 2.0)
                    let rx = CGFloat(cos(ang)) * (38 + p * 12) * scale
                    let ry = CGFloat(sin(ang)) * 12 * scale - CGFloat(i * 6) * scale
                    Capsule()
                        .fill(i % 2 == 0 ? accent : Color.white.opacity(0.85))
                        .frame(width: 12 * scale, height: 3 * scale)
                        .opacity(op * 0.82)
                        .offset(x: rx, y: ry)
                }
            case .shyPeek:
                let op = sin(p * .pi)
                Text("!")
                    .font(.system(size: 14 * scale, weight: .heavy))
                    .foregroundColor(accent)
                    .opacity(op)
                    .offset(x: -44 * scale, y: (-42 - p * 6) * scale)
            case .confettiBurst:
                let op = sin(p * .pi)
                let palette: [Color] = [
                    accent,
                    Color(red: 1.0, green: 0.74, blue: 0.20),
                    Color(red: 0.26, green: 0.90, blue: 0.64),
                    Color(red: 1.0, green: 0.42, blue: 0.62),
                    Color(red: 0.64, green: 0.52, blue: 1.0),
                    Color.white,
                    Color(red: 1.0, green: 0.56, blue: 0.18),
                    Color(red: 0.20, green: 0.84, blue: 1.0)
                ]
                ForEach(0..<8, id: \.self) { i in
                    let ang = Double(i) * (.pi / 4.0) - .pi / 8.0
                    let dist = CGFloat(24 + p * 48) * scale
                    let gravity = CGFloat(p * p * 26) * scale
                    Text(i % 3 == 0 ? "★" : (i % 2 == 0 ? "◆" : "●"))
                        .font(.system(size: 13 * scale, weight: .bold))
                        .foregroundColor(palette[i])
                        .opacity(op)
                        .offset(
                            x: CGFloat(cos(ang)) * dist,
                            y: CGFloat(sin(ang)) * dist - 16 * scale + gravity
                        )
                }
            case .none:
                EmptyView()
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func bubbleView(scale: CGFloat) -> some View {
        switch viewModel.displayMood {
        case .waitingAuth(let headline, let title, let extraCount, let conversationId):
            let extra = extraCount > 0 ? " +\(extraCount)" : ""
            let isDemo = conversationId == "demo"
            let subline = isDemo
                ? "\(title)"
                : "「\(PetMood.truncate(title, maxChars: 10))」\(extra) · 点我"
            twoLineOrangeAlertCard(headline: headline, subline: subline, scale: scale)

        case .completed(let title):
            if viewModel.showCompletedBubble {
                emeraldDonePill(text: "✓ 已完成: \(PetMood.truncate(title, maxChars: 10))", scale: scale)
            } else {
                EmptyView()
            }

        default:
            if let chat = viewModel.chatMessage {
                warmCompanionBubble(text: chat, scale: scale)
            } else if case .working(let title, let count) = viewModel.displayMood,
                      (viewModel.showWorkingBubble || viewModel.isHovering) {
                let label = count > 1
                    ? "⚡ \(count) 个运行中"
                    : "⚡ \(PetMood.truncate(title, maxChars: 10))"
                subtleDarkPill(text: label, scale: scale)
            } else if case .idle = viewModel.displayMood, viewModel.isHovering {
                subtleDarkPill(text: "🤖 点我翻跟头 · 右键更多", scale: scale)
            } else {
                EmptyView()
            }
        }
    }

    private func warmCompanionBubble(text: String, scale: CGFloat) -> some View {
        let fontSize: CGFloat = 10.5 * scale
        let padH: CGFloat = 11.0 * scale
        let padV: CGFloat = 6.5 * scale
        let corner: CGFloat = 12.0 * scale
        let topBg = Color(red: 0.10, green: 0.13, blue: 0.19).opacity(0.94)
        let botBg = Color(red: 0.07, green: 0.09, blue: 0.14).opacity(0.95)
        let grad = LinearGradient(colors: [topBg, botBg], startPoint: .top, endPoint: .bottom)
        let border = primaryAccent.opacity(0.48)

        return VStack(spacing: 0) {
            Text(text)
                .font(.system(size: fontSize, weight: .bold))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.horizontal, padH)
                .padding(.vertical, padV)
                .background(RoundedRectangle(cornerRadius: corner).fill(grad))
                .overlay(RoundedRectangle(cornerRadius: corner).stroke(border, lineWidth: 1.0))

            SpeechPointerTriangle()
                .fill(botBg)
                .frame(width: 9 * scale, height: 5 * scale)
        }
        .shadow(color: Color.black.opacity(0.28), radius: 5 * scale, x: 0, y: 2.5 * scale)
    }

    private func twoLineOrangeAlertCard(headline: String, subline: String, scale: CGFloat) -> some View {
        let headSize: CGFloat = 11.5 * scale
        let subSize: CGFloat = 9.5 * scale
        let padH: CGFloat = 11.0 * scale
        let padV: CGFloat = 6.5 * scale
        let corner: CGFloat = 12.0 * scale
        let shadowR: CGFloat = 7.0 * scale
        let shadowY: CGFloat = 3.0 * scale
        let bobY: CGFloat = CGFloat(sin(viewModel.floatPhase * 1.15)) * 1.5 * scale
        let topColor = Color(red: 1.0, green: 0.62, blue: 0.11)
        let botColor = Color(red: 0.92, green: 0.34, blue: 0.05)
        let grad = LinearGradient(colors: [topColor, botColor], startPoint: .top, endPoint: .bottom)
        let glow = Color(red: 0.95, green: 0.42, blue: 0.08).opacity(0.45)

        return VStack(spacing: 0) {
            VStack(spacing: 1.5 * scale) {
                Text(headline)
                    .font(.system(size: headSize, weight: .heavy))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(subline)
                    .font(.system(size: subSize, weight: .semibold))
                    .foregroundColor(Color.white.opacity(0.92))
                    .lineLimit(1)
            }
            .padding(.horizontal, padH)
            .padding(.vertical, padV)
            .background(RoundedRectangle(cornerRadius: corner).fill(grad))
            .overlay(RoundedRectangle(cornerRadius: corner).stroke(Color.white.opacity(0.45), lineWidth: 1))

            SpeechPointerTriangle()
                .fill(botColor)
                .frame(width: 10 * scale, height: 5 * scale)
        }
        .shadow(color: glow, radius: shadowR, x: 0, y: shadowY)
        .offset(y: bobY)
    }

    private func emeraldDonePill(text: String, scale: CGFloat) -> some View {
        let fontSize: CGFloat = 10.5 * scale
        let padH: CGFloat = 10.0 * scale
        let padV: CGFloat = 5.0 * scale
        let shadowR: CGFloat = 6.0 * scale
        let shadowY: CGFloat = 2.5 * scale
        let topColor = Color(red: 0.14, green: 0.84, blue: 0.56)
        let botColor = Color(red: 0.05, green: 0.60, blue: 0.44)
        let grad = LinearGradient(colors: [topColor, botColor], startPoint: .top, endPoint: .bottom)

        return Text(text)
            .font(.system(size: fontSize, weight: .bold))
            .foregroundColor(.white)
            .lineLimit(1)
            .padding(.horizontal, padH)
            .padding(.vertical, padV)
            .background(Capsule().fill(grad))
            .overlay(Capsule().stroke(Color.white.opacity(0.38), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.30), radius: shadowR, x: 0, y: shadowY)
    }

    private func subtleDarkPill(text: String, scale: CGFloat) -> some View {
        let fontSize: CGFloat = 10.5 * scale
        let padH: CGFloat = 10.0 * scale
        let padV: CGFloat = 5.0 * scale
        let shadowR: CGFloat = 5.0 * scale
        let shadowY: CGFloat = 2.5 * scale
        let fg = Color(red: 0.95, green: 0.98, blue: 1.0)
        let bg = Color(red: 0.10, green: 0.16, blue: 0.28).opacity(0.92)
        let stroke = Color(red: 0.0, green: 0.90, blue: 1.0).opacity(0.65)

        return Text(text)
            .font(.system(size: fontSize, weight: .semibold))
            .foregroundColor(fg)
            .lineLimit(1)
            .padding(.horizontal, padH)
            .padding(.vertical, padV)
            .background(Capsule().fill(bg))
            .overlay(Capsule().stroke(stroke, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.28), radius: shadowR, x: 0, y: shadowY)
    }
}

private extension Int {
    var toCGFloat: CGFloat { CGFloat(self) }
}
