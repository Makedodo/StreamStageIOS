import SwiftUI

struct SceneCanvasView: View {
    let style: SceneBackdropStyle

    var body: some View {
        GeometryReader { geo in
            switch style {
            case .moonCrater:
                MoonCraterBackdrop(size: geo.size)
            case .neonStudio:
                NeonStudioBackdrop(size: geo.size)
            case .cyberGrid:
                CyberGridBackdrop(size: geo.size)
            case .sunsetRetro:
                SunsetRetroBackdrop(size: geo.size)
            }
        }
        .ignoresSafeArea()
    }
}

private struct MoonCraterBackdrop: View {
    let size: CGSize

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.02, green: 0.02, blue: 0.05), Color(red: 0.08, green: 0.09, blue: 0.14)],
                startPoint: .top,
                endPoint: .center
            )

            Canvas { ctx, sz in
                for i in 0..<75 {
                    let x = CGFloat((i * 97) % max(1, Int(sz.width)))
                    let y = CGFloat((i * 53) % max(1, Int(sz.height * 0.45)))
                    let r: CGFloat = (i % 5 == 0) ? 2.2 : 1.1
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                        with: .color(.white.opacity(i % 3 == 0 ? 0.85 : 0.4))
                    )
                }
            }

            VStack(spacing: 0) {
                Spacer()
                ZStack {
                    LinearGradient(
                        colors: [
                            Color(red: 0.46, green: 0.47, blue: 0.50),
                            Color(red: 0.28, green: 0.29, blue: 0.32),
                            Color(red: 0.18, green: 0.19, blue: 0.22)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: size.height * 0.48)

                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [.black, Color(red: 0.06, green: 0.06, blue: 0.08), Color(red: 0.36, green: 0.37, blue: 0.40)],
                                center: .center,
                                startRadius: 10,
                                endRadius: size.width * 0.34
                            )
                        )
                        .frame(width: size.width * 0.68, height: 104)
                        .overlay(
                            Ellipse()
                                .stroke(Color.white.opacity(0.18), lineWidth: 2)
                        )
                        .offset(y: 78)
                }
            }
        }
    }
}

private struct NeonStudioBackdrop: View {
    let size: CGSize

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.01, blue: 0.14), Color(red: 0.14, green: 0.03, blue: 0.24), .black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(Color.cyan.opacity(0.32))
                .blur(radius: 90)
                .frame(width: size.width * 0.8)
                .offset(x: -size.width * 0.25, y: -size.height * 0.2)
            Circle()
                .fill(Color.pink.opacity(0.3))
                .blur(radius: 100)
                .frame(width: size.width * 0.9)
                .offset(x: size.width * 0.28, y: size.height * 0.15)
        }
    }
}

private struct CyberGridBackdrop: View {
    let size: CGSize

    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.04, blue: 0.08)
            Canvas { ctx, sz in
                var path = Path()
                let step: CGFloat = 34
                for x in stride(from: 0, through: sz.width, by: step) {
                    path.move(to: CGPoint(x: x, y: sz.height * 0.42))
                    path.addLine(to: CGPoint(x: x, y: sz.height))
                }
                for y in stride(from: sz.height * 0.42, through: sz.height, by: step) {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: sz.width, y: y))
                }
                ctx.stroke(path, with: .color(.cyan.opacity(0.28)), lineWidth: 1)
            }
        }
    }
}

private struct SunsetRetroBackdrop: View {
    let size: CGSize

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.12, green: 0.04, blue: 0.24), Color(red: 0.56, green: 0.16, blue: 0.34), Color(red: 0.95, green: 0.48, blue: 0.22)],
                startPoint: .top,
                endPoint: .bottom
            )
            Circle()
                .fill(LinearGradient(colors: [.yellow, .orange, .pink], startPoint: .top, endPoint: .bottom))
                .frame(width: size.width * 0.52)
                .offset(y: -40)
        }
    }
}
