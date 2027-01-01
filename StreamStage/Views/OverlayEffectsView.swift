import SwiftUI

struct GlassSmashOverlay: View {
    @State private var shardProgress: CGFloat = 0
    @State private var impactFlash: Double = 0.75

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.white.opacity(impactFlash)

                Canvas { ctx, size in
                    let center = CGPoint(x: size.width * 0.51, y: size.height * 0.40)
                    let rays: [(Double, CGFloat)] = [
                        (0.08, 0.78), (0.56, 0.62), (1.12, 0.82), (1.68, 0.58),
                        (2.18, 0.76), (2.74, 0.64), (3.22, 0.84), (3.85, 0.56),
                        (4.42, 0.74), (4.98, 0.68), (5.52, 0.79), (5.98, 0.52)
                    ]

                    for (angle, scale) in rays {
                        let len = max(size.width, size.height) * scale
                        let p1 = CGPoint(
                            x: center.x + CGFloat(cos(angle + 0.07)) * len * 0.28,
                            y: center.y + CGFloat(sin(angle + 0.07)) * len * 0.28
                        )
                        let p2 = CGPoint(
                            x: center.x + CGFloat(cos(angle - 0.05)) * len * 0.62,
                            y: center.y + CGFloat(sin(angle - 0.05)) * len * 0.62
                        )
                        let p3 = CGPoint(
                            x: center.x + CGFloat(cos(angle + 0.03)) * len,
                            y: center.y + CGFloat(sin(angle + 0.03)) * len
                        )

                        var crack = Path()
                        crack.move(to: center)
                        crack.addLine(to: p1)
                        crack.addLine(to: p2)
                        crack.addLine(to: p3)

                        ctx.stroke(crack, with: .color(.black.opacity(0.62)), lineWidth: 3.4)
                        ctx.stroke(crack, with: .color(.white.opacity(0.92)), lineWidth: 1.4)

                        var branch = Path()
                        branch.move(to: p1)
                        branch.addLine(to: CGPoint(
                            x: p1.x + CGFloat(cos(angle + 0.55)) * 46,
                            y: p1.y + CGFloat(sin(angle + 0.55)) * 46
                        ))
                        ctx.stroke(branch, with: .color(.white.opacity(0.7)), lineWidth: 1.0)
                    }

                    for ring in [34.0, 82.0, 142.0] {
                        let r = CGRect(x: center.x - ring, y: center.y - ring, width: ring * 2, height: ring * 2)
                        ctx.stroke(Path(ellipseIn: r), with: .color(.black.opacity(0.45)), lineWidth: 2.8)
                        ctx.stroke(Path(ellipseIn: r), with: .color(.white.opacity(0.8)), lineWidth: 1.2)
                    }
                }

                ForEach(0..<10, id: \.self) { i in
                    let angle = Double(i) * (2.0 * .pi / 10.0) + 0.25
                    let dist = shardProgress * CGFloat(90 + (i % 3) * 55)
                    TriangleShard()
                        .fill(Color.white.opacity(Double(max(0, 0.85 - shardProgress * 0.7))))
                        .frame(width: CGFloat(10 + (i % 4) * 5), height: CGFloat(14 + (i % 3) * 6))
                        .rotationEffect(.degrees(Double(shardProgress) * Double(i % 2 == 0 ? 220 : -190)))
                        .position(
                            x: geo.size.width * 0.51 + CGFloat(cos(angle)) * dist,
                            y: geo.size.height * 0.40 + CGFloat(sin(angle)) * dist + shardProgress * shardProgress * 180
                        )
                }
            }
            .onAppear {
                withAnimation(.easeOut(duration: 0.16)) {
                    impactFlash = 0
                }
                withAnimation(.easeOut(duration: 1.15)) {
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
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY * 0.85))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

struct DustShockwaveOverlay: View {
    @State private var expand: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            Ellipse()
                .stroke(Color.white.opacity(Double(max(0, 0.65 - expand * 0.65))), lineWidth: max(1, 7 * (1 - expand)))
                .frame(width: 90 + expand * 280, height: 22 + expand * 52)
                .position(x: geo.size.width / 2, y: geo.size.height - 110)
                .onAppear {
                    withAnimation(.easeOut(duration: 0.52)) {
                        expand = 1.0
                    }
                }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

struct EmperorSpotlightOverlay: View {
    @State private var alpha: Double = 0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                Path { p in
                    p.move(to: CGPoint(x: geo.size.width * 0.35, y: 0))
                    p.addLine(to: CGPoint(x: geo.size.width * 0.65, y: 0))
                    p.addLine(to: CGPoint(x: geo.size.width * 0.92, y: geo.size.height))
                    p.addLine(to: CGPoint(x: geo.size.width * 0.08, y: geo.size.height))
                    p.closeSubpath()
                }
                .fill(
                    LinearGradient(
                        colors: [Color(red: 1.0, green: 0.84, blue: 0.32).opacity(0.32), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .opacity(alpha)
            }
            .onAppear {
                withAnimation(.easeOut(duration: 0.28)) {
                    alpha = 1.0
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

struct MeteorShowerOverlay: View {
    @State private var fallProgress: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<7, id: \.self) { i in
                    Capsule()
                        .fill(LinearGradient(colors: [.white, Color.orange, .clear], startPoint: .bottom, endPoint: .top))
                        .frame(width: 5, height: 110)
                        .rotationEffect(.degrees(26))
                        .position(
                            x: CGFloat((i * 68) % Int(max(120, geo.size.width))) + fallProgress * -110,
                            y: -140 + fallProgress * (geo.size.height + 320) - CGFloat(i * 75)
                        )
                        .shadow(color: .orange.opacity(0.8), radius: 6)
                }
            }
            .onAppear {
                withAnimation(.linear(duration: 0.95).repeatForever(autoreverses: false)) {
                    fallProgress = 1.0
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

struct HeartBurstOverlay: View {
    @State private var rise: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<12, id: \.self) { i in
                    Image(systemName: "heart.fill")
                        .font(.system(size: CGFloat(15 + (i % 3) * 6)))
                        .foregroundStyle(i % 3 == 0 ? Color.white : Color(red: 0.98, green: 0.25, blue: 0.36))
                        .position(
                            x: geo.size.width * 0.20 + CGFloat((i * 49) % Int(max(120, geo.size.width * 0.6))),
                            y: geo.size.height * 0.80 - rise * (geo.size.height * 0.56) - CGFloat(i % 5) * 24
                        )
                        .opacity(Double(max(0, 1.0 - rise * 0.95)))
                }
            }
            .onAppear {
                withAnimation(.easeOut(duration: 1.25)) {
                    rise = 1.0
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}