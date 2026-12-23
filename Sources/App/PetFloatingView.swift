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
        switch viewModel.displayMood {
        case .waitingAuth, .completed:
            return true
        case .working, .idle:
            return false
        }
    }

    private var floatOffsetY: CGFloat {
        let amp: CGFloat = viewModel.displayMood.isWaitingAuth ? 5.5 : 3.8
        return CGFloat(sin(viewModel.floatPhase)) * amp + viewModel.hopOffset
    }

    private var tiltAngle: Angle {
        let deg = sin(viewModel.floatPhase * 0.6) * (viewModel.displayMood.isWaitingAuth ? 2.2 : 1.5)
        return .degrees(deg)
    }

    public var body: some View {
        let scale = CGFloat(viewModel.petScale)
        VStack(spacing: 4 * scale) {
            // Top Smart Speech Bubble Area (reserved height prevents jumping)
            ZStack(alignment: .bottom) {
                bubbleView(scale: scale)
            }
            .frame(height: 74 * scale, alignment: .bottom)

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
            .frame(width: 210 * scale, height: 248 * scale)
            .shadow(color: Color.black.opacity(0.28), radius: 10 * scale, x: 0, y: 6 * scale)
            .rotationEffect(tiltAngle)
            .offset(y: floatOffsetY)
        }
        .padding(.horizontal, 12 * scale)
        .padding(.bottom, 10 * scale)
        .frame(width: 310 * scale, height: 340 * scale, alignment: .bottom)
        .background(Color.clear)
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

        case .working(let title, _):
            if viewModel.showWorkingBubble || viewModel.isHovering {
                subtleDarkPill(text: "⚡ 运行中: \(PetMood.truncate(title, maxChars: 13))", scale: scale)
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
        let stroke = Color(red: 0.72, green: 0.64, blue: 0.98).opacity(0.45)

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
