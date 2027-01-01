import SwiftUI

struct GlassSmashOverlay: View {
    @State private var shardProgress: Double = 0.0
    @State private var flashOpacity: Double = 0.65

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.white
                    .opacity(flashOpacity)
                    .blendMode(.screen)

                Canvas { ctx, size in
                    let cx: CGFloat = size.width * 0.50
                    let cy: CGFloat = size.height * 0.44
                    let center = CGPoint(x: cx, y: cy)
                    let maxLen: CGFloat = max(size.width, size.height) * 0.72
                    let primaryAngles: [Double] = [0.08, 0.55, 1.08, 1.52, 2.08, 2.66, 3.18, 3.74, 4.28, 4.92, 5.46, 5.95]

                    for (idx, angle) in primaryAngles.enumerated() {
                        let jitter: Double = idx.isMultiple(of: 2) ? 0.07 : -0.06
                        let midFactor: CGFloat = 0.30 + CGFloat((idx * 17) % 20) * 0.01
                        let endFactor: CGFloat = 0.72 + CGFloat((idx * 23) % 28) * 0.01

                        let midX: CGFloat = cx + CGFloat(cos(angle + jitter)) * maxLen * midFactor
                        let midY: CGFloat = cy + CGFloat(sin(angle + jitter)) * maxLen * midFactor
                        let endX: CGFloat = cx + CGFloat(cos(angle - jitter * 0.6)) * maxLen * endFactor
                        let endY: CGFloat = cy + CGFloat(sin(angle - jitter * 0.6)) * maxLen * endFactor

                        var crack = Path()
                        crack.move(to: center)
                        crack.addLine(to: CGPoint(x: midX, y: midY))
                        crack.addLine(to: CGPoint(x: endX, y: endY))

                        // Shadow pass for glass thickness
                        ctx.stroke(
                            crack,
                            with: .color(Color.black.opacity(0.45)),
                            style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round)
                        )
                        // Highlight pass
                        ctx.stroke(
                            crack,
                            with: .color(Color.white.opacity(0.92)),
                            style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                        )

                        // Secondary branch crack
                        let branchAngle: Double = angle + (idx.isMultiple(of: 2) ? 0.36 : -0.34)
                        let branchLen: CGFloat = 46.0 + CGFloat((idx * 29) % 72)
                        var branch = Path()
                        branch.move(to: CGPoint(x: midX, y: midY))
                        branch.addLine(
                            to: CGPoint(
                                x: midX + CGFloat(cos(branchAngle)) * branchLen,
                                y: midY + CGFloat(sin(branchAngle)) * branchLen
                            )
                        )
                        ctx.stroke(
                            branch,
                            with: .color(Color.white.opacity(0.68)),
                            lineWidth: 1.0
                        )
                    }

                    let radii: [CGFloat] = [34.0, 74.0, 128.0, 196.0]
                    for (rIdx, r) in radii.enumerated() {
                        var ring = Path()
                        let segments: Int = 12
                        for s in 0...segments {
                            let theta: Double = (Double(s) / Double(segments)) * (.pi * 2.0)
                            let wobble: CGFloat = 1.0 + CGFloat(((s + rIdx) * 13) % 14 - 7) * 0.02
                            let px: CGFloat = cx + CGFloat(cos(theta)) * r * wobble
                            let py: CGFloat = cy + CGFloat(sin(theta)) * r * wobble
                            if s == 0 {
                                ring.move(to: CGPoint(x: px, y: py))
                            } else {
                                ring.addLine(to: CGPoint(x: px, y: py))
                            }
                        }
                        ring.closeSubpath()
                        ctx.stroke(ring, with: .color(Color.white.opacity(0.50)), lineWidth: 1.1)
                    }
                }

                ForEach(0..<14, id: \.self) { index in
                    GlassShardView(
                        index: index,
                        progress: shardProgress,
                        size: geo.size
                    )
                }
            }
            .onAppear {
                withAnimation(.easeOut(duration: 0.16)) {
                    flashOpacity = 0.0
                }
                withAnimation(.timingCurve(0.16, 1.0, 0.30, 1.0, duration: 0.95)) {
                    shardProgress = 1.0
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

private struct TriangleShard: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY * 0.72))
        path.addLine(to: CGPoint(x: rect.midX * 0.45, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct GlassShardView: View {
    let index: Int
    let progress: Double
    let size: CGSize

    var body: some View {
        let count: Double = 14.0
        let idx: Double = Double(index)
        let angle: Double = (idx / count) * (.pi * 2.0) + Double(index % 3) * 0.25
        let baseSpread: CGFloat = 85.0 + CGFloat((index * 37) % 150)
        let spread: CGFloat = CGFloat(progress) * baseSpread
        let dx: CGFloat = CGFloat(cos(angle)) * spread
        let gravity: CGFloat = CGFloat(progress * progress) * 280.0
        let dy: CGFloat = CGFloat(sin(angle)) * spread + gravity
        let shardWidth: CGFloat = 20.0 + CGFloat((index * 19) % 34)
        let shardHeight: CGFloat = shardWidth * 1.28
        let direction: Double = index.isMultiple(of: 2) ? 1.0 : -1.0
        let spinDegrees: Double = direction * (135.0 + Double(index * 21)) * progress
        let opacity: Double = max(0.0, 1.0 - progress * 1.12)
        let originX: CGFloat = size.width * 0.50
        let originY: CGFloat = size.height * 0.44

        TriangleShard()
            .fill(Color.white.opacity(0.24))
            .overlay(
                TriangleShard()
                    .stroke(Color.white.opacity(0.68), lineWidth: 1.0)
            )
            .frame(width: shardWidth, height: shardHeight)
            .rotationEffect(.degrees(spinDegrees))
            .offset(x: dx, y: dy)
            .opacity(opacity)
            .position(x: originX, y: originY)
    }
}

struct DustShockwaveOverlay: View {
    @State private var wave: Double = 0.0

    var body: some View {
        GeometryReader { geo in
            let w: CGFloat = geo.size.width
            let h: CGFloat = geo.size.height
            let scale: CGFloat = 0.45 + CGFloat(wave) * 1.85
            let opacity: Double = max(0.0, 0.72 - wave * 0.72)

            ZStack {
                Ellipse()
                    .stroke(Color(white: 0.78).opacity(opacity), lineWidth: 3.0)
                    .frame(width: w * 0.52, height: 54.0)
                    .scaleEffect(x: scale, y: scale * 0.72)
                    .blur(radius: 2.0 + CGFloat(wave) * 5.0)
                    .position(x: w * 0.50, y: h * 0.80)

                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(white: 0.65).opacity(opacity * 0.35),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 8.0,
                            endRadius: 150.0
                        )
                    )
                    .frame(width: w * 0.90, height: 110.0)
                    .scaleEffect(x: 0.70 + CGFloat(wave) * 0.75, y: 1.0 + CGFloat(wave) * 0.45)
                    .position(x: w * 0.50, y: h * 0.79)
            }
            .onAppear {
                withAnimation(.easeOut(duration: 0.70)) {
                    wave = 1.0
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

struct EmperorSpotlightOverlay: View {
    @State private var intensity: Double = 0.0

    var body: some View {
        GeometryReader { geo in
            let w: CGFloat = geo.size.width
            let h: CGFloat = geo.size.height

            ZStack {
                // Darken edges
                RadialGradient(
                    colors: [
                        Color.clear,
                        Color.black.opacity(0.62 * intensity)
                    ],
                    center: UnitPoint(x: 0.50, y: 0.48),
                    startRadius: w * 0.24,
                    endRadius: max(w, h) * 0.72
                )

                // Overhead warm beam cone
                SpotlightCone()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 1.0, green: 0.90, blue: 0.62).opacity(0.32 * intensity),
                                Color(red: 1.0, green: 0.86, blue: 0.52).opacity(0.10 * intensity),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .blendMode(.screen)
            }
            .onAppear {
                withAnimation(.easeOut(duration: 0.35)) {
                    intensity = 1.0
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

private struct SpotlightCone: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX - 36.0, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX + 36.0, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX * 0.92, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX * 0.08, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct MeteorShowerOverlay: View {
    @State private var fallProgress: CGFloat = 0.0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<8, id: \.self) { index in
                    MeteorStreakView(
                        index: index,
                        progress: fallProgress,
                        size: geo.size
                    )
                }
            }
            .onAppear {
                withAnimation(.linear(duration: 1.05).repeatForever(autoreverses: false)) {
                    fallProgress = 1.0
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

private struct MeteorStreakView: View {
    let index: Int
    let progress: CGFloat
    let size: CGSize

    var body: some View {
        let safeWidth: Int = max(120, Int(size.width))
        let startX: CGFloat = CGFloat((index * 71 + 40) % safeWidth) + 80.0
        let xOffset: CGFloat = progress * -210.0
        let yOffset: CGFloat = -140.0 + progress * (size.height + 340.0) - CGFloat(index * 75)
        let tailHeight: CGFloat = 88.0 + CGFloat((index * 17) % 52)
        let width: CGFloat = index.isMultiple(of: 2) ? 5.5 : 3.5

        Capsule()
            .fill(
                LinearGradient(
                    colors: [
                        Color.white,
                        Color(red: 1.0, green: 0.78, blue: 0.36),
                        Color(red: 0.95, green: 0.36, blue: 0.14).opacity(0.65),
                        Color.clear
                    ],
                    startPoint: .bottom,
                    endPoint: .top
                )
            )
            .frame(width: width, height: tailHeight)
            .rotationEffect(.degrees(26.0))
            .position(x: startX + xOffset, y: yOffset)
            .shadow(color: Color.orange.opacity(0.75), radius: 8.0)
    }
}

struct HeartBurstOverlay: View {
    @State private var rise: CGFloat = 0.0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<14, id: \.self) { index in
                    HeartParticleView(
                        index: index,
                        rise: rise,
                        size: geo.size
                    )
                }
            }
            .onAppear {
                withAnimation(.easeOut(duration: 1.35)) {
                    rise = 1.0
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

private struct HeartParticleView: View {
    let index: Int
    let rise: CGFloat
    let size: CGSize

    var body: some View {
        let safeRange: Int = max(120, Int(size.width * 0.72))
        let baseX: CGFloat = size.width * 0.14 + CGFloat((index * 47) % safeRange)
        let sway: CGFloat = CGFloat(sin(Double(rise) * 4.5 + Double(index))) * 14.0
        let posY: CGFloat = size.height * 0.86 - rise * (size.height * 0.64) - CGFloat((index % 5) * 26)
        let fontSize: CGFloat = CGFloat(16 + (index % 4) * 7)
        let color: Color = index.isMultiple(of: 2)
            ? Color(red: 0.96, green: 0.30, blue: 0.44)
            : Color(red: 1.0, green: 0.46, blue: 0.56)
        let opacity: Double = Double(max(0.0, 1.0 - rise * 0.92))

        Image(systemName: "heart.fill")
            .font(.system(size: fontSize))
            .foregroundStyle(color)
            .position(x: baseX + sway, y: posY)
            .opacity(opacity)
    }
}