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

    private var isAlertPose: Bool {
        if viewModel.activeTrick == .happyWave { return true }
        switch viewModel.displayMood {
        case .waitingAuth, .completed:
            return true
        case .working, .idle:
            return false
        }
    }

    private var isWorking: Bool {
        if case .working = viewModel.displayMood { return true }
        return false
    }

    private var primaryAccent: Color {
        switch viewModel.displayMood {
        case .waitingAuth:
            return Color(red: 1.0, green: 0.58, blue: 0.12)
        case .completed:
            return Color(red: 0.18, green: 0.88, blue: 0.58)
        case .working:
            return Color(red: 0.22, green: 0.86, blue: 1.0)
        case .idle:
            return Color(red: 0.30, green: 0.82, blue: 0.98)
        }
    }

    private var hoverY: CGFloat {
        let phase = viewModel.floatPhase
        let baseAmp: CGFloat = viewModel.displayMood.isWaitingAuth ? 8.0 : 6.5
        let base = CGFloat(sin(phase)) * baseAmp + viewModel.hopOffset
        if viewModel.activeTrick == .boostJump {
            let p = viewModel.trickProgress
            return base - CGFloat(sin(p * .pi)) * 22.0
        }
        return base
    }

    private var hoverX: CGFloat {
        let phase = viewModel.floatPhase
        let base = CGFloat(sin(phase * 0.5)) * 5.0
        if viewModel.activeTrick == .peekAround {
            let p = viewModel.trickProgress
            return base + CGFloat(sin(p * 2.0 * .pi)) * 16.0
        }
        return base
    }

    private var tiltAngle: Angle {
        let base = sin(viewModel.floatPhase * 0.5) * 3.2
        switch viewModel.activeTrick {
        case .peekAround:
            return .degrees(base + sin(viewModel.trickProgress * 2.0 * .pi) * 10.5)
        case .sleepyDoze:
            return .degrees(sin(viewModel.trickProgress * .pi) * 11.0)
        default:
            return .degrees(base)
        }
    }

    private var spinYDegrees: Double {
        if viewModel.activeTrick == .spin360 {
            let p = viewModel.trickProgress
            // Smooth cubic ease-in-out 360° spin
            let eased = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
            return eased * 360.0
        }
        return 0
    }

    private var squashXY: (CGFloat, CGFloat) {
        if viewModel.activeTrick == .boostJump {
            let p = viewModel.trickProgress
            if p < 0.2 {
                let s = CGFloat(sin(p / 0.2 * .pi))
                return (1.0 + 0.08 * s, 1.0 - 0.08 * s)
            } else if p < 0.8 {
                let s = CGFloat(sin((p - 0.2) / 0.6 * .pi))
                return (1.0 - 0.05 * s, 1.0 + 0.07 * s)
            }
        }
        return (1.0, 1.0)
    }

    public var body: some View {
        let scale = CGFloat(viewModel.petScale)
        let (sx, sy) = squashXY
        VStack(spacing: 4 * scale) {
            // Top Smart Speech Bubble Area
            ZStack(alignment: .bottom) {
                bubbleView(scale: scale)
            }
            .frame(height: 74 * scale, alignment: .bottom)

            // Robot + Dynamic Anti-Gravity Halo + Orbiting Sparks Layer
            ZStack {
                // Ground pulsing thruster halo
                antiGravityHalo(scale: scale)
                    .offset(y: 106 * scale)

                // Orbiting cyber motes when working, or trick holos
                particlesOverlay(scale: scale)

                // Mag-Lev Mini Robot Sprite
                Group {
                    if let img = (isAlertPose ? (viewModel.alertImage ?? viewModel.idleImage) : (viewModel.idleImage ?? viewModel.alertImage)) {
                        Image(nsImage: img)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                    } else {
                        Text("🤖")
                            .font(.system(size: 88 * scale))
                    }
                }
                .frame(width: 210 * scale, height: 242 * scale)
                .shadow(color: primaryAccent.opacity(viewModel.displayMood.isWaitingAuth ? 0.35 : 0.22), radius: 10 * scale, x: 0, y: 6 * scale)
                .scaleEffect(x: sx, y: sy)
                .rotation3DEffect(.degrees(spinYDegrees), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
                .rotationEffect(tiltAngle)
                .offset(x: hoverX * scale, y: hoverY * scale)
            }
            .frame(width: 260 * scale, height: 256 * scale)
        }
        .padding(.horizontal, 12 * scale)
        .padding(.bottom, 10 * scale)
        .frame(width: 310 * scale, height: 356 * scale, alignment: .bottom)
        .background(Color.clear)
    }

    private func antiGravityHalo(scale: CGFloat) -> some View {
        let pulse = 0.5 + 0.5 * sin(viewModel.floatPhase)
        let flare: Double = (viewModel.activeTrick == .boostJump || viewModel.activeTrick == .spin360) ? 0.42 : 0.0
        let outerW = (104.0 + pulse * 18.0 + flare * 30.0) * Double(scale)
        let outerH = (18.0 + pulse * 4.0) * Double(scale)
        let innerW = (62.0 + pulse * 10.0) * Double(scale)
        let innerH = (10.0 + pulse * 2.5) * Double(scale)
        let accent = primaryAccent

        return Canvas { ctx, size in
            let cx = size.width / 2
            let cy = size.height / 2
            let outerRect = CGRect(x: cx - outerW / 2, y: cy - outerH / 2, width: outerW, height: outerH)
            let innerRect = CGRect(x: cx - innerW / 2, y: cy - innerH / 2, width: innerW, height: innerH)
            ctx.stroke(Path(ellipseIn: outerRect), with: .color(accent.opacity(0.28 + pulse * 0.24 + flare)), lineWidth: 2.0)
            ctx.fill(Path(ellipseIn: innerRect), with: .color(accent.opacity(0.14 + pulse * 0.16 + flare * 0.5)))
        }
        .frame(width: 180 * scale, height: 34 * scale)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func particlesOverlay(scale: CGFloat) -> some View {
        let phase = viewModel.floatPhase
        let accent = primaryAccent

        ZStack {
            // Orbiting holographic cyan sparks when Antigravity is actively working
            if isWorking {
                ForEach(0..<3, id: \.self) { idx in
                    let angle = phase * 0.95 + Double(idx) * (2.0 * .pi / 3.0)
                    let ox = CGFloat(cos(angle)) * 88 * scale
                    let oy = CGFloat(sin(angle)) * 28 * scale - 10 * scale
                    let front = sin(angle) >= 0
                    Circle()
                        .fill(accent)
                        .frame(width: (front ? 7.5 : 4.5) * scale, height: (front ? 7.5 : 4.5) * scale)
                        .opacity(front ? 0.92 : 0.42)
                        .shadow(color: accent, radius: 4 * scale)
                        .offset(x: ox, y: oy)
                }
            }

            // Ambient gentle floating starlight dots when idle
            if case .idle = viewModel.displayMood {
                ForEach(0..<2, id: \.self) { idx in
                    let a = phase * 0.45 + Double(idx) * .pi
                    let ox = CGFloat(cos(a)) * 82 * scale
                    let oy = CGFloat(sin(a * 1.4)) * 34 * scale - 32 * scale
                    Circle()
                        .fill(Color.white.opacity(0.55))
                        .frame(width: 4 * scale, height: 4 * scale)
                        .offset(x: ox, y: oy)
                }
            }

            // Playful trick holographic overlays
            if viewModel.activeTrick == .spin360 || viewModel.activeTrick == .boostJump {
                let p = viewModel.trickProgress
                let r = CGFloat(54 + p * 46) * scale
                let op = sin(p * .pi)
                ForEach(0..<4, id: \.self) { i in
                    let ang = Double(i) * (.pi / 2.0) + .pi / 4.0
                    Text("✦")
                        .font(.system(size: 16 * scale, weight: .bold))
                        .foregroundColor(accent)
                        .opacity(op)
                        .offset(x: CGFloat(cos(ang)) * r, y: CGFloat(sin(ang)) * r - 18 * scale)
                }
            } else if viewModel.activeTrick == .happyWave {
                let p = viewModel.trickProgress
                Text("♪")
                    .font(.system(size: 20 * scale, weight: .bold))
                    .foregroundColor(accent)
                    .opacity(sin(p * .pi))
                    .offset(x: 68 * scale, y: (-68 - p * 26) * scale)
            } else if viewModel.activeTrick == .peekAround {
                let p = viewModel.trickProgress
                Text("?")
                    .font(.system(size: 19 * scale, weight: .heavy))
                    .foregroundColor(accent)
                    .opacity(sin(p * .pi))
                    .offset(x: CGFloat(sin(p * 2.0 * .pi)) * 22 * scale + 56 * scale, y: -86 * scale)
            } else if viewModel.activeTrick == .sleepyDoze {
                let p = viewModel.trickProgress
                Text("Z")
                    .font(.system(size: 17 * scale, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.75))
                    .opacity(sin(p * .pi))
                    .offset(x: 62 * scale, y: (-62 - p * 34) * scale)
                Text("z")
                    .font(.system(size: 12 * scale, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.55))
                    .opacity(sin(p * .pi))
                    .offset(x: 46 * scale, y: (-44 - p * 26) * scale)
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
                : "来自「\(PetMood.truncate(title, maxChars: 12))」\(extra) · 点我处理"
            twoLineOrangeAlertCard(headline: headline, subline: subline, scale: scale)

        case .completed(let title):
            if viewModel.showCompletedBubble {
                emeraldDonePill(text: "✓ 已完成: \(PetMood.truncate(title, maxChars: 14))", scale: scale)
            } else {
                EmptyView()
            }

        case .working(let title, let count):
            if viewModel.showWorkingBubble || viewModel.isHovering {
                let label = count > 1
                    ? "⚡ \(count) 个任务运行中 · \(PetMood.truncate(title, maxChars: 9))"
                    : "⚡ 运行中: \(PetMood.truncate(title, maxChars: 12))"
                subtleDarkPill(text: label, scale: scale)
            } else {
                EmptyView()
            }

        case .idle:
            if viewModel.isHovering {
                subtleDarkPill(text: "🤖 反重力空闲中 · 右键设置", scale: scale)
            } else {
                EmptyView()
            }
        }
    }

    private func twoLineOrangeAlertCard(headline: String, subline: String, scale: CGFloat) -> some View {
        let headSize: CGFloat = 13.0 * scale
        let subSize: CGFloat = 10.5 * scale
        let padH: CGFloat = 15.0 * scale
        let padV: CGFloat = 9.0 * scale
        let corner: CGFloat = 16.0 * scale
        let shadowR: CGFloat = 10.0 * scale
        let shadowY: CGFloat = 4.0 * scale
        let bobY: CGFloat = CGFloat(sin(viewModel.floatPhase * 1.15)) * 2.0 * scale
        let topColor = Color(red: 1.0, green: 0.62, blue: 0.11)
        let botColor = Color(red: 0.92, green: 0.34, blue: 0.05)
        let grad = LinearGradient(colors: [topColor, botColor], startPoint: .top, endPoint: .bottom)
        let glow = Color(red: 0.95, green: 0.42, blue: 0.08).opacity(0.48)

        return VStack(spacing: 0) {
            VStack(spacing: 2 * scale) {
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
                .frame(width: 14 * scale, height: 7 * scale)
        }
        .shadow(color: glow, radius: shadowR, x: 0, y: shadowY)
        .offset(y: bobY)
    }

    private func emeraldDonePill(text: String, scale: CGFloat) -> some View {
        let fontSize: CGFloat = 12.5 * scale
        let padH: CGFloat = 14.0 * scale
        let padV: CGFloat = 7.0 * scale
        let shadowR: CGFloat = 8.0 * scale
        let shadowY: CGFloat = 4.0 * scale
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
            .shadow(color: Color.black.opacity(0.32), radius: shadowR, x: 0, y: shadowY)
    }

    private func subtleDarkPill(text: String, scale: CGFloat) -> some View {
        let fontSize: CGFloat = 11.5 * scale
        let padH: CGFloat = 12.0 * scale
        let padV: CGFloat = 6.0 * scale
        let shadowR: CGFloat = 6.0 * scale
        let shadowY: CGFloat = 3.0 * scale
        let fg = Color(red: 0.92, green: 0.94, blue: 1.0)
        let bg = Color(red: 0.09, green: 0.11, blue: 0.18).opacity(0.88)
        let stroke = Color(red: 0.28, green: 0.84, blue: 1.0).opacity(0.45)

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
