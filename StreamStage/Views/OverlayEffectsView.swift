import SwiftUI

struct GlassSmashOverlay: View {
    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, size in
                let center = CGPoint(x: size.width * 0.52, y: size.height * 0.42)
                let angles: [Double] = [0.1, 0.72, 1.3, 1.95, 2.55, 3.1, 3.8, 4.45, 5.15, 5.78]
                for angle in angles {
                    var p = Path()
                    p.move(to: center)
                    let length = max(size.width, size.height) * 0.65
                    let mid = CGPoint(
                        x: center.x + cos(angle + 0.06) * length * 0.45,
                        y: center.y + sin(angle + 0.06) * length * 0.45
                    )
                    let end = CGPoint(
                        x: center.x + cos(angle - 0.04) * length,
                        y: center.y + sin(angle - 0.04) * length
                    )
                    p.addLine(to: mid)
                    p.addLine(to: end)
                    ctx.stroke(p, with: .color(.white.opacity(0.88)), lineWidth: 2.2)
                }

                for ring in [42.0, 92.0, 155.0] {
                    let rect = CGRect(
                        x: center.x - ring,
                        y: center.y - ring,
                        width: ring * 2,
                        height: ring * 2
                    )
                    ctx.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.55)), lineWidth: 1.5)
                }
            }
            .overlay(alignment: .center) {
                HStack(spacing: 24) {
                    Image(systemName: "star.fill").foregroundStyle(.yellow).font(.system(size: 30)).offset(y: -45)
                    Image(systemName: "star.fill").foregroundStyle(.yellow).font(.system(size: 22)).offset(y: -75)
                    Image(systemName: "star.fill").foregroundStyle(.orange).font(.system(size: 26)).offset(y: -30)
                }
                .shadow(color: .yellow.opacity(0.8), radius: 8)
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
                ForEach(0..<8, id: \.self) { i in
                    Capsule()
                        .fill(LinearGradient(colors: [.yellow, .orange, .clear], startPoint: .bottom, endPoint: .top))
                        .frame(width: 8, height: 95)
                        .rotationEffect(.degrees(22))
                        .position(
                            x: CGFloat((i * 59) % Int(max(100, geo.size.width))) + fallProgress * -90,
                            y: -120 + fallProgress * (geo.size.height + 280) - CGFloat(i * 65)
                        )
                        .shadow(color: .orange, radius: 10)
                }
            }
            .onAppear {
                withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) {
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
                ForEach(0..<14, id: \.self) { i in
                    Image(systemName: "heart.fill")
                        .font(.system(size: CGFloat(18 + (i % 4) * 8)))
                        .foregroundStyle(i % 2 == 0 ? Color.pink : Color.red)
                        .position(
                            x: geo.size.width * 0.15 + CGFloat((i * 47) % Int(max(120, geo.size.width * 0.7))),
                            y: geo.size.height * 0.85 - rise * (geo.size.height * 0.65) - CGFloat(i % 5) * 28
                        )
                        .opacity(Double(max(0, 1.0 - rise * 0.9)))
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
