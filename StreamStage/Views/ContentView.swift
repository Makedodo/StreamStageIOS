import SwiftUI

struct ContentView: View {
    @EnvironmentObject var cameraManager: DepthCameraManager
    @EnvironmentObject var eventEngine: EventEngine
    @EnvironmentObject var bridgeClient: EventBridgeClient
    @EnvironmentObject var streamManager: RTMPStreamManager

    @State private var showEditor = false
    @State private var showBridge = false
    @State private var showStreamSettings = false
    @State private var showCameraControls = false

    var body: some View {
        ZStack {
            broadcastStage
                .ignoresSafeArea()

            VStack(spacing: 8) {
                topStatusBar
                goalBar

                if let banner = eventEngine.bannerText {
                    Text(banner.uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.8)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.78))
                        .foregroundStyle(eventEngine.bannerAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                HStack(alignment: .top) {
                    eventColumn(side: "left")
                    Spacer()
                    eventColumn(side: "right")
                }
                .padding(.top, 14)

                Spacer()

                if showCameraControls {
                    depthTuningPanel
                }

                bottomToolbar
            }
            .padding(.top, 6)
            .padding(.bottom, 10)
        }
        .offset(x: eventEngine.screenShakeX, y: eventEngine.screenShakeY)
        .onAppear {
            cameraManager.start()
            streamManager.frameProvider = {
                renderStageFrame()
            }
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
        .sheet(isPresented: $showStreamSettings) {
            StreamSettingsView()
                .environmentObject(streamManager)
        }
    }

    private var broadcastStage: some View {
        ZStack {
            SceneCanvasView(style: eventEngine.currentScene.backdrop)

            if eventEngine.showEmperorSpotlight {
                EmperorSpotlightOverlay()
            }

            GeometryReader { geo in
                if let cgImage = cameraManager.cutoutImage {
                    Image(decorative: cgImage, scale: 1.0, orientation: .up)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geo.size.width, height: geo.size.height * 0.74, alignment: .bottom)
                        .scaleEffect(x: eventEngine.streamerScale * eventEngine.streamerScaleX,
                                     y: eventEngine.streamerScale * eventEngine.streamerScaleY,
                                     anchor: .bottom)
                        .rotationEffect(.degrees(eventEngine.streamerRotation), anchor: .center)
                        .offset(y: eventEngine.streamerOffsetY)
                        .opacity(eventEngine.streamerOpacity)
                        .frame(width: geo.size.width, height: geo.size.height - 96, alignment: .bottom)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "viewfinder")
                            .font(.system(size: 36, weight: .light))
                            .foregroundStyle(.white.opacity(0.6))
                        Text(cameraManager.statusError ?? cameraManager.activeSensorLabel)
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.75))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }

            SceneForegroundLayer(style: eventEngine.currentScene.backdrop)

            if eventEngine.showDustWave {
                DustShockwaveOverlay()
            }
            if let flash = eventEngine.flashColor {
                flash.opacity(0.55).allowsHitTesting(false)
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
        }
    }

    @MainActor
    private func renderStageFrame() -> CGImage? {
        let renderer = ImageRenderer(
            content: broadcastStage.frame(width: 360, height: 640)
        )
        renderer.scale = 2.0 // 720x1280
        return renderer.cgImage
    }

    private var topStatusBar: some View {
        HStack {
            HStack(spacing: 6) {
                Circle()
                    .fill(streamManager.isLive ? Color.red : (cameraManager.isDepthAvailable ? Color(red: 0.25, green: 0.85, blue: 0.45) : Color.orange))
                    .frame(width: 6, height: 6)
                Text(streamManager.isLive ? "LIVE" : (cameraManager.activeCamera == .frontTrueDepth ? "TrueDepth" : "LiDAR"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))

            Spacer()

            Menu {
                ForEach(eventEngine.scenes) { scene in
                    Button(scene.name) {
                        eventEngine.selectScene(scene)
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(eventEngine.currentScene.name)
                        .font(.system(size: 11, weight: .semibold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(.horizontal, 12)
    }

    private var goalBar: some View {
        let target = max(1, eventEngine.currentScene.goalTarget)
        let ratio = min(1.0, Double(eventEngine.goalProgress) / Double(target))

        return VStack(spacing: 4) {
            HStack(spacing: 6) {
                Text("\(eventEngine.goalProgress)/\(target)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                Text(eventEngine.currentScene.goalLabel)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(.white.opacity(0.72))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(0.2))
                    Rectangle()
                        .fill(Color.white)
                        .frame(width: geo.size.width * ratio)
                        .animation(.easeOut(duration: 0.25), value: ratio)
                }
            }
            .frame(height: 3)
            .frame(maxWidth: 196)
        }
    }

    private func eventColumn(side: String) -> some View {
        let rules = eventEngine.currentScene.events.filter { $0.isEnabled && $0.side == side }
        return VStack(alignment: side == "left" ? .leading : .trailing, spacing: 4) {
            ForEach(rules) { rule in
                let isActive = eventEngine.activeEvents.contains(where: { $0.rule.id == rule.id })
                Button {
                    eventEngine.trigger(rule: rule, sender: "TEST")
                } label: {
                    HStack(spacing: 6) {
                        if side == "left" {
                            Rectangle()
                                .fill(isActive ? Color.white : Color.white.opacity(0.28))
                                .frame(width: 2, height: 14)
                        }
                        Text(rule.label)
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.4)
                            .foregroundStyle(isActive ? .black : .white.opacity(0.95))
                            .lineLimit(1)
                        if side == "right" {
                            Rectangle()
                                .fill(isActive ? Color.white : Color.white.opacity(0.28))
                                .frame(width: 2, height: 14)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(isActive ? Color.white : Color.black.opacity(0.58))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
        }
    }

    private var depthTuningPanel: some View {
        VStack(spacing: 8) {
            Picker("Режим", selection: $cameraManager.cutoutMode) {
                ForEach(CutoutMode.allCases) { mode in
                    Text(mode.shortName).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                Text("Дист: \(String(format: "%.2f", cameraManager.depthCutoffMeters)) м")
                    .font(.system(size: 11, design: .monospaced))
                    .frame(width: 92, alignment: .leading)
                Slider(value: $cameraManager.depthCutoffMeters, in: 0.4...4.0, step: 0.05)
                    .tint(.white)
            }

            HStack {
                Text("Край: \(String(format: "%.2f", cameraManager.edgeSoftness))")
                    .font(.system(size: 11, design: .monospaced))
                    .frame(width: 92, alignment: .leading)
                Slider(value: $cameraManager.edgeSoftness, in: 0.05...0.7, step: 0.02)
                    .tint(.white)
            }
        }
        .padding(12)
        .background(Color.black.opacity(0.76), in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 12)
    }

    private var bottomToolbar: some View {
        HStack(spacing: 4) {
            dockButton("arrow.triangle.2.circlepath.camera", label: "Камера") {
                cameraManager.toggleCamera()
            }
            dockButton("slider.horizontal.3", label: "Depth", isHighlighted: showCameraControls) {
                withAnimation(.easeOut(duration: 0.2)) {
                    showCameraControls.toggle()
                }
            }
            dockButton("dot.radiowaves.left.and.right", label: streamManager.isLive ? "LIVE" : "Эфир", isHighlighted: streamManager.isLive, activeColor: .red) {
                showStreamSettings = true
            }
            dockButton("square.grid.2x2", label: "Сцена") {
                showEditor = true
            }
            dockButton(
                bridgeClient.isConnected ? "link" : "wifi.slash",
                label: "Мост",
                isHighlighted: bridgeClient.isConnected
            ) {
                showBridge = true
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 14))
    }

    private func dockButton(
        _ systemName: String,
        label: String,
        isHighlighted: Bool = false,
        activeColor: Color = .white,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: systemName)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isHighlighted ? (activeColor == .white ? .black : .white) : .white)
                Text(label)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(isHighlighted ? (activeColor == .white ? .black.opacity(0.85) : .white) : .white.opacity(0.75))
            }
            .frame(width: 56, height: 42)
            .background(isHighlighted ? activeColor : Color.clear, in: RoundedRectangle(cornerRadius: 10))
        }
    }
}