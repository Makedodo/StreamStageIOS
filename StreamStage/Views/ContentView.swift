import SwiftUI

struct ContentView: View {
    @EnvironmentObject var cameraManager: DepthCameraManager
    @EnvironmentObject var eventEngine: EventEngine
    @EnvironmentObject var bridgeClient: EventBridgeClient

    @State private var showEditor = false
    @State private var showBridge = false
    @State private var showCameraControls = false

    var body: some View {
        ZStack {
            SceneCanvasView(style: eventEngine.currentScene.backdrop)

            if let cgImage = cameraManager.cutoutImage {
                Image(decorative: cgImage, scale: 1.0, orientation: .up)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(eventEngine.streamerScale)
                    .rotationEffect(.degrees(eventEngine.streamerRotation))
                    .offset(y: eventEngine.streamerOffsetY)
                    .opacity(eventEngine.streamerOpacity)
                    .ignoresSafeArea(edges: .bottom)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "person.crop.rectangle.stack")
                        .font(.system(size: 56))
                        .foregroundStyle(.white.opacity(0.65))
                    Text(cameraManager.statusError ?? cameraManager.activeSensorLabel)
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(.horizontal, 28)
                }
            }

            if let flash = eventEngine.flashColor {
                flash.opacity(0.55).ignoresSafeArea().allowsHitTesting(false)
            }
            if eventEngine.showGlassSmash {
                GlassSmashOverlay()
            }
            if eventEngine.showMeteors {
                MeteorShowerOverlay()
            }
            if eventEngine.showHearts {
                HeartBurstOverlay()
            }

            VStack(spacing: 10) {
                topStatusBar
                goalBar

                if let banner = eventEngine.bannerText {
                    Text(banner)
                        .font(.headline.weight(.bold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(eventEngine.bannerAccent.opacity(0.92))
                        .foregroundStyle(.black)
                        .clipShape(Capsule())
                        .transition(.scale.combined(with: .opacity))
                }

                HStack(alignment: .center) {
                    eventColumn(side: "left")
                    Spacer()
                    eventColumn(side: "right")
                }
                .padding(.horizontal, 8)

                Spacer()

                if showCameraControls {
                    depthTuningPanel
                }

                bottomToolbar
            }
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .offset(x: eventEngine.screenShakeX, y: eventEngine.screenShakeY)
        .onAppear {
            cameraManager.start()
        }
        .sheet(isPresented: $showEditor) {
            SceneEditorView(scene: eventEngine.currentScene)
                .environmentObject(eventEngine)
        }
        .sheet(isPresented: $showBridge) {
            BridgeSettingsView()
                .environmentObject(bridgeClient)
                .environmentObject(eventEngine)
        }
    }

    private var topStatusBar: some View {
        HStack {
            HStack(spacing: 6) {
                Circle()
                    .fill(cameraManager.isDepthAvailable ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                Text(cameraManager.activeSensorLabel)
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: Capsule())

            Spacer()

            Menu {
                ForEach(eventEngine.scenes) { scene in
                    Button(scene.name) {
                        eventEngine.selectScene(scene)
                    }
                }
            } label: {
                Label(eventEngine.currentScene.name, systemImage: "film.stack")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            .tint(.white)
        }
        .padding(.horizontal, 12)
    }

    private var goalBar: some View {
        let target = max(1, eventEngine.currentScene.goalTarget)
        let ratio = min(1.0, Double(eventEngine.goalProgress) / Double(target))

        return VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "heart.fill")
                    .foregroundStyle(.pink)
                    .font(.caption2)
                Text("\(eventEngine.goalProgress) / \(target)")
                    .font(.caption2.monospacedDigit().weight(.bold))
                Text("· \(eventEngine.currentScene.goalLabel)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.yellow)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.2))
                    Capsule()
                        .fill(LinearGradient(colors: [.pink, .orange, .yellow], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * ratio)
                        .animation(.spring(response: 0.35), value: ratio)
                }
            }
            .frame(height: 8)
            .frame(maxWidth: 240)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
    }

    private func eventColumn(side: String) -> some View {
        let rules = eventEngine.currentScene.events.filter { $0.isEnabled && $0.side == side }
        return VStack(alignment: side == "left" ? .leading : .trailing, spacing: 6) {
            ForEach(rules) { rule in
                Button {
                    eventEngine.trigger(rule: rule, sender: "TEST")
                } label: {
                    HStack(spacing: 6) {
                        if side == "left" {
                            Image(systemName: rule.icon)
                                .foregroundStyle(rule.accentColor)
                                .font(.caption2)
                        }
                        Text(rule.label)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if side == "right" {
                            Image(systemName: rule.icon)
                                .foregroundStyle(rule.accentColor)
                                .font(.caption2)
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.62), in: Capsule())
                    .overlay(
                        Capsule()
                            .stroke(rule.accentColor.opacity(0.75), lineWidth: 1)
                    )
                }
            }
        }
    }

    private var depthTuningPanel: some View {
        VStack(spacing: 8) {
            Picker("Режим вырезания", selection: $cameraManager.cutoutMode) {
                ForEach(CutoutMode.allCases) { mode in
                    Text(mode.shortName).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                Text("Дистанция: \(String(format: "%.2f", cameraManager.depthCutoffMeters)) м")
                    .font(.caption.monospacedDigit())
                Slider(value: $cameraManager.depthCutoffMeters, in: 0.4...4.0, step: 0.05)
            }

            HStack {
                Text("Мягкость края: \(String(format: "%.2f", cameraManager.edgeSoftness))")
                    .font(.caption.monospacedDigit())
                Slider(value: $cameraManager.edgeSoftness, in: 0.05...0.7, step: 0.02)
            }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 12)
    }

    private var bottomToolbar: some View {
        HStack(spacing: 14) {
            Button {
                cameraManager.toggleCamera()
            } label: {
                toolbarIcon("arrow.triangle.2.circlepath.camera.fill", label: "Камера")
            }

            Button {
                withAnimation(.spring()) {
                    showCameraControls.toggle()
                }
            } label: {
                toolbarIcon("slider.horizontal.3", label: "Depth")
            }

            Button {
                showEditor = true
            } label: {
                toolbarIcon("wand.and.stars", label: "Сцена")
            }

            Button {
                showBridge = true
            } label: {
                toolbarIcon(
                    bridgeClient.isConnected ? "antenna.radiowaves.left.and.right" : "wifi.slash",
                    label: "Мост",
                    tint: bridgeClient.isConnected ? .green : .white
                )
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
    }

    private func toolbarIcon(_ systemName: String, label: String, tint: Color = .white) -> some View {
        VStack(spacing: 2) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
        }
        .frame(width: 54)
    }
}
