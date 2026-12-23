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
            return base - CGFloat(sin(p * .pi)) * 26.0
        case .backflip, .frontflip:
            return base - CGFloat(sin(p * .pi)) * 22.0
        case .cheerTripleHop:
            return base - CGFloat(abs(sin(p * 3.0 * .pi))) * 15.0
        case .happyDance:
            return base - CGFloat(abs(sin(p * 2.0 * .pi))) * 13.0
        case .patrolGlide:
            return base + CGFloat(sin(p * 4.0 * .pi)) * 4.0
        case .sendLove:
            return base - CGFloat(sin(p * .pi)) * 9.0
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
            return base + CGFloat(sin(p * 2.0 * .pi)) * 22.0
        case .peekAround:
            return base + CGFloat(sin(p * 2.0 * .pi)) * 9.5
        case .happyDance:
            return base + CGFloat(sin(p * 2.0 * .pi)) * 10.0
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
            return .degrees(cos(p * 2.0 * .pi) * 14.0)
        case .happyWave:
            return .degrees(base + sin(p * 6.0 * .pi) * 11.0)
        case .happyDance:
            return .degrees(sin(p * 2.0 * .pi) * 9.0)
        case .cheerTripleHop:
            return .degrees(sin(p * 3.0 * .pi) * 7.0)
        case .peekAround:
            return .degrees(base + sin(p * 2.0 * .pi) * 11.0)
        case .sleepyDoze:
            return .degrees(sin(p * .pi) * 11.0)
        default:
            return .degrees(base)
        }
    }

    private var spinYDegrees: Double {
        if viewModel.activeTrick == .spin360 {
            let p = viewModel.trickProgress
            let eased = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
            return eased * 360.0
        }
        return 0
    }

    private var squashXY: (CGFloat, CGFloat) {
        let p = viewModel.trickProgress
        switch viewModel.activeTrick {
        case .backflip, .frontflip, .doubleFlip:
            if p < 0.14 {
                let s = CGFloat(sin(p / 0.14 * .pi))
                return (1.0 + 0.11 * s, 1.0 - 0.11 * s)
            } else if p > 0.86 {
                let s = CGFloat(sin((p - 0.86) / 0.14 * .pi))
                return (1.0 + 0.11 * s, 1.0 - 0.11 * s)
            }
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
                .shadow(color: primaryAccent.opacity(viewModel.displayMood.isWaitingAuth ? 0.35 : 0.22), radius: 6 * scale, x: 0, y: 3 * scale)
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
        let flare: Double = isStunt ? 0.35 : 0.0
        let outerW = (52.0 + pulse * 8.0 + flare * 12.0) * Double(scale)
        let outerH = (9.0 + pulse * 1.8) * Double(scale)
        let innerW = (30.0 + pulse * 4.0) * Double(scale)
        let innerH = (5.0 + pulse * 1.0) * Double(scale)
        let accent = primaryAccent

        let isRainy = (viewModel.activeWeatherSkin == .rainy && !viewModel.displayMood.isWaitingAuth)
        return Canvas { ctx, size in
            let cx = size.width / 2
            let cy = size.height / 2
            let outerRect = CGRect(x: cx - outerW / 2, y: cy - outerH / 2, width: outerW, height: outerH)
            let innerRect = CGRect(x: cx - innerW / 2, y: cy - innerH / 2, width: innerW, height: innerH)
            ctx.stroke(Path(ellipseIn: outerRect), with: .color(accent.opacity(0.28 + pulse * 0.22 + flare)), lineWidth: 1.3)
            if isRainy {
                let ripple = CGFloat((viewModel.floatPhase * 0.35).truncatingRemainder(dividingBy: 1.0))
                let rw = (outerW + ripple * 28.0 * Double(scale))
                let rh = (outerH + ripple * 5.0 * Double(scale))
                let rRect = CGRect(x: cx - rw / 2, y: cy - rh / 2, width: rw, height: rh)
                ctx.stroke(Path(ellipseIn: rRect), with: .color(accent.opacity(Double(1.0 - ripple) * 0.32)), lineWidth: 1.0)
            }
            ctx.fill(Path(ellipseIn: innerRect), with: .color(accent.opacity(0.10 + pulse * 0.08 + flare * 0.3)))
        }
        .frame(width: 118 * scale, height: 22 * scale)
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
                let pulse = 0.22 + 0.16 * sin(phase * 0.8)
                var arc = Path()
                arc.addArc(center: CGPoint(x: cx, y: cy - 10 * scale), radius: 56 * scale, startAngle: .degrees(215), endAngle: .degrees(325), clockwise: false)
                ctx.stroke(arc, with: .color(accent.opacity(pulse)), style: StrokeStyle(lineWidth: 2.0 * scale, lineCap: .round))
            case .cloudy:
                break
            case .rainy:
                var shield = Path()
                shield.addArc(center: CGPoint(x: cx, y: cy - 12 * scale), radius: 56 * scale, startAngle: .degrees(205), endAngle: .degrees(335), clockwise: false)
                ctx.stroke(shield, with: .color(accent.opacity(0.46)), style: StrokeStyle(lineWidth: 2.0 * scale, lineCap: .round))
                for idx in 0..<3 {
                    let frac = (phase * 0.26 + Double(idx) * 0.33).truncatingRemainder(dividingBy: 1.0)
                    let rx = cx + CGFloat(-42 + idx * 42) * scale - CGFloat(frac * 10) * scale
                    let ry = cy - 64 * scale + CGFloat(frac * 98) * scale
                    var drop = Path()
                    drop.move(to: CGPoint(x: rx, y: ry))
                    drop.addLine(to: CGPoint(x: rx - 2.5 * scale, y: ry + 9 * scale))
                    ctx.stroke(drop, with: .color(accent.opacity(sin(frac * .pi) * 0.50)), style: StrokeStyle(lineWidth: 1.2 * scale, lineCap: .round))
                }
            case .snowy:
                for idx in 0..<4 {
                    let frac = (phase * 0.12 + Double(idx) * 0.25).truncatingRemainder(dividingBy: 1.0)
                    let baseOff = CGFloat(-42 + idx * 28) * scale
                    let sx = cx + baseOff + CGFloat(sin(phase * 0.6 + Double(idx) * 1.9)) * 7 * scale
                    let sy = cy - 60 * scale + CGFloat(frac * 104) * scale
                    let r = (1.6 + Double(idx % 2) * 0.6) * Double(scale)
                    let dot = CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2)
                    ctx.fill(Path(ellipseIn: dot), with: .color(Color.white.opacity(sin(frac * .pi) * 0.72)))
                }
            case .stormy:
                let spark = 0.5 + 0.5 * sin(phase * 2.8)
                if spark > 0.35 {
                    let sp = CGRect(x: cx - 28 * scale - 2.8 * scale, y: cy - 42 * scale - 2.8 * scale, width: 5.6 * scale, height: 5.6 * scale)
                    ctx.fill(Path(ellipseIn: sp), with: .color(accent.opacity(spark * 0.85)))
                }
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
                Text("·")
                    .font(.system(size: 16 * scale, weight: .bold))
                    .foregroundColor(accent)
                    .opacity(sin(p * .pi))
                    .offset(x: 34 * scale, y: (-34 - p * 12) * scale)
            case .happyDance:
                let op = sin(p * .pi)
                Text("♪")
                    .font(.system(size: 12 * scale, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.85))
                    .opacity(op)
                    .offset(x: -34 * scale, y: (-30 - p * 16) * scale)
                Text("♫")
                    .font(.system(size: 12 * scale, weight: .bold))
                    .foregroundColor(accent)
                    .opacity(op)
                    .offset(x: 36 * scale, y: (-34 - p * 14) * scale)
            case .sendLove:
                let op = sin(p * .pi)
                Text("+1")
                    .font(.system(size: 11 * scale, weight: .bold))
                    .foregroundColor(accent)
                    .opacity(op)
                    .offset(x: 24 * scale, y: (-30 - p * 18) * scale)
                Text("▲")
                    .font(.system(size: 9 * scale, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.82))
                    .opacity(op)
                    .offset(x: -22 * scale, y: (-34 - p * 20) * scale)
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
            case .none:
                EmptyView()
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func bubbleView(scale: CGFloat) -> some View {
        switch viewModel.displayMood {
        case .waitingAuth(let headline, let title, let extraCount, _):
            let extra = extraCount > 0 ? " +\(extraCount)" : ""
            let isDemo = title.contains("点击气泡")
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
