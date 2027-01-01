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

/// Передний слой сцены (перекрывает нижнюю часть стримера при падении в кратер).
struct SceneForegroundLayer: View {
    let style: SceneBackdropStyle

    var body: some View {
        if style == .moonCrater {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let pitWidth = min(w * 0.78, 340)
                let pitHeight: CGFloat = 92
                let pitCenterY = h - 108

                ZStack {
                    // Нижний участок лунного грунта ниже передней кромки ямы
                    Canvas { ctx, size in
                        let frontArc = Path { p in
                            p.move(to: CGPoint(x: 0, y: pitCenterY))
                            p.addLine(to: CGPoint(x: (size.width - pitWidth) / 2, y: pitCenterY))
                            p.addQuadCurve(
                                to: CGPoint(x: (size.width + pitWidth) / 2, y: pitCenterY),
                                control: CGPoint(x: size.width / 2, y: pitCenterY + pitHeight)
                            )
                            p.addLine(to: CGPoint(x: size.width, y: pitCenterY))
                            p.addLine(to: CGPoint(x: size.width, y: size.height))
                            p.addLine(to: CGPoint(x: 0, y: size.height))
                            p.closeSubpath()
                        }

                        ctx.fill(
                            frontArc,
                            with: .linearGradient(
                                Gradient(colors: [
                                    Color(red: 0.34, green: 0.35, blue: 0.37),
                                    Color(red: 0.20, green: 0.21, blue: 0.23),
                                    Color(red: 0.11, green: 0.11, blue: 0.13)
                                ]),
                                startPoint: CGPoint(x: 0, y: pitCenterY),
                                endPoint: CGPoint(x: 0, y: size.height)
                            )
                        )

                        // Подсвеченная передняя кромка кратера
                        let rim = Path { p in
                            p.move(to: CGPoint(x: (size.width - pitWidth) / 2, y: pitCenterY))
                            p.addQuadCurve(
                                to: CGPoint(x: (size.width + pitWidth) / 2, y: pitCenterY),
                                control: CGPoint(x: size.width / 2, y: pitCenterY + pitHeight)
                            )
                        }
                        ctx.stroke(rim, with: .color(.white.opacity(0.28)), lineWidth: 2.5)

                        // Мелкая фактура камней на переднем плане
                        for i in 0..<95 {
                            let rx = CGFloat((i * 73 + 17) % max(1, Int(size.width)))
                            let ry = pitCenterY + 34 + CGFloat((i * 41) % max(1, Int(max(20, size.height - pitCenterY - 24))))
                            let rw = CGFloat(2 + (i % 6))
                            let rh = rw * 0.52
                            let dot = CGRect(x: rx, y: ry, width: rw, height: rh)
                            ctx.fill(
                                Path(ellipseIn: dot),
                                with: .color(i % 2 == 0 ? .white.opacity(0.08) : .black.opacity(0.25))
                            )
                        }
                    }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }
}

private struct MoonCraterBackdrop: View {
    let size: CGSize

    var body: some View {
        let horizonY = size.height * 0.50
        let pitWidth = min(size.width * 0.78, 340)
        let pitHeight: CGFloat = 92
        let pitCenterY = size.height - 108

        ZStack {
            // Космос: глубокий чёрный без синего пластика
            LinearGradient(
                colors: [
                    Color(red: 0.01, green: 0.01, blue: 0.02),
                    Color(red: 0.04, green: 0.04, blue: 0.05)
                ],
                startPoint: .top,
                endPoint: .center
            )

            // Сдержанные звёзды (разная яркость и размер)
            Canvas { ctx, sz in
                for i in 0..<60 {
                    let x = CGFloat((i * 113 + 29) % max(1, Int(sz.width)))
                    let y = CGFloat((i * 67 + 13) % max(1, Int(horizonY - 12)))
                    let r: CGFloat = (i % 11 == 0) ? 1.9 : ((i % 4 == 0) ? 1.3 : 0.8)
                    let alpha = (i % 7 == 0) ? 0.85 : 0.35
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(alpha)))
                }
            }

            // Поверхность луны с неровным горизонтом, кратерами и зерном
            Canvas { ctx, sz in
                var ground = Path()
                ground.move(to: CGPoint(x: 0, y: horizonY + 4))
                let segments = 24
                for i in 0...segments {
                    let t = CGFloat(i) / CGFloat(segments)
                    let x = t * sz.width
                    let ridge = sin(Double(i) * 1.1) * 5.0 + cos(Double(i) * 2.3) * 3.0
                    ground.addLine(to: CGPoint(x: x, y: horizonY + CGFloat(ridge)))
                }
                ground.addLine(to: CGPoint(x: sz.width, y: sz.height))
                ground.addLine(to: CGPoint(x: 0, y: sz.height))
                ground.closeSubpath()

                ctx.fill(
                    ground,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(red: 0.44, green: 0.45, blue: 0.46),
                            Color(red: 0.30, green: 0.31, blue: 0.33),
                            Color(red: 0.16, green: 0.17, blue: 0.19)
                        ]),
                        startPoint: CGPoint(x: 0, y: horizonY),
                        endPoint: CGPoint(x: 0, y: sz.height)
                    )
                )

                // Горизонтальный светлый край (контровой свет солнца)
                var rimLine = Path()
                for i in 0...segments {
                    let t = CGFloat(i) / CGFloat(segments)
                    let x = t * sz.width
                    let ridge = sin(Double(i) * 1.1) * 5.0 + cos(Double(i) * 2.3) * 3.0
                    if i == 0 {
                        rimLine.move(to: CGPoint(x: x, y: horizonY + CGFloat(ridge)))
                    } else {
                        rimLine.addLine(to: CGPoint(x: x, y: horizonY + CGFloat(ridge)))
                    }
                }
                ctx.stroke(rimLine, with: .color(.white.opacity(0.22)), lineWidth: 1.5)

                // Фоновые кратеры для масштаба
                let craters: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                    (0.18, 0.57, 68, 16),
                    (0.76, 0.59, 92, 20),
                    (0.38, 0.63, 46, 11),
                    (0.84, 0.72, 58, 15),
                    (0.14, 0.75, 42, 10)
                ]
                for (fx, fy, cw, ch) in craters {
                    let rect = CGRect(x: sz.width * fx - cw / 2, y: sz.height * fy - ch / 2, width: cw, height: ch)
                    ctx.fill(Path(ellipseIn: rect), with: .color(.black.opacity(0.36)))
                    ctx.stroke(Path(ellipseIn: rect.insetBy(dx: -1, dy: -1)), with: .color(.white.opacity(0.10)), lineWidth: 1)
                }

                // Реголит (камушки, тени, пыль)
                for i in 0..<240 {
                    let x = CGFloat((i * 89 + 19) % max(1, Int(sz.width)))
                    let y = horizonY + 8 + CGFloat((i * 53 + 7) % max(1, Int(sz.height - horizonY)))
                    let w = CGFloat(1.5 + Double(i % 7) * 0.9)
                    let h = w * 0.45
                    let rect = CGRect(x: x, y: y, width: w, height: h)
                    let color: Color = (i % 3 == 0) ? .white.opacity(0.09) : .black.opacity(0.22)
                    ctx.fill(Path(ellipseIn: rect), with: .color(color))
                }

                // Внутренняя чёрная полость главной дыры (за спиной стримера)
                let pitRect = CGRect(
                    x: (sz.width - pitWidth) / 2,
                    y: pitCenterY - pitHeight * 0.52,
                    width: pitWidth,
                    height: pitHeight * 1.15
                )
                ctx.fill(
                    Path(ellipseIn: pitRect),
                    with: .radialGradient(
                        Gradient(colors: [
                            .black,
                            Color(red: 0.02, green: 0.02, blue: 0.03),
                            Color(red: 0.14, green: 0.14, blue: 0.16)
                        ]),
                        center: CGPoint(x: sz.width / 2, y: pitCenterY + 6),
                        startRadius: 12,
                        endRadius: pitWidth * 0.54
                    )
                )
                ctx.stroke(Path(ellipseIn: pitRect), with: .color(.black.opacity(0.65)), lineWidth: 4)
            }
        }
    }
}

private struct NeonStudioBackdrop: View {
    let size: CGSize

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.04, blue: 0.06)
            LinearGradient(
                colors: [Color(red: 0.09, green: 0.05, blue: 0.16).opacity(0.9), .clear, .black.opacity(0.75)],
                startPoint: .top,
                endPoint: .bottom
            )
            // Архитектурная световая панель вместо размытых шаров
            Rectangle()
                .fill(LinearGradient(colors: [Color.white.opacity(0.09), .clear], startPoint: .top, endPoint: .bottom))
                .frame(width: size.width * 0.58, height: size.height * 0.62)
                .overlay(
                    Rectangle()
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                )
                .offset(y: -40)
        }
    }
}

private struct CyberGridBackdrop: View {
    let size: CGSize

    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.04, blue: 0.05)
            Canvas { ctx, sz in
                let horizon = sz.height * 0.52
                var path = Path()
                let vanish = CGPoint(x: sz.width / 2, y: horizon)
                for i in -8...8 {
                    let bottomX = sz.width / 2 + CGFloat(i) * (sz.width * 0.14)
                    path.move(to: vanish)
                    path.addLine(to: CGPoint(x: bottomX, y: sz.height))
                }
                for row in 0..<12 {
                    let t = pow(Double(row) / 11.0, 2.0)
                    let y = horizon + CGFloat(t) * (sz.height - horizon)
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: sz.width, y: y))
                }
                ctx.stroke(path, with: .color(.white.opacity(0.16)), lineWidth: 1)
            }
        }
    }
}

private struct SunsetRetroBackdrop: View {
    let size: CGSize

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.06, blue: 0.14),
                    Color(red: 0.34, green: 0.13, blue: 0.22),
                    Color(red: 0.72, green: 0.32, blue: 0.20)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            Circle()
                .fill(LinearGradient(colors: [Color(red: 1.0, green: 0.85, blue: 0.55), Color(red: 0.90, green: 0.36, blue: 0.22)], startPoint: .top, endPoint: .bottom))
                .frame(width: size.width * 0.48)
                .offset(y: -48)
        }
    }
}