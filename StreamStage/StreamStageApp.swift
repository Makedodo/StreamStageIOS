import SwiftUI

@main
struct StreamStageApp: App {
    @StateObject private var cameraManager = DepthCameraManager()
    @StateObject private var eventEngine = EventEngine()
    @StateObject private var bridgeClient = EventBridgeClient()
    @StateObject private var streamManager = RTMPStreamManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(cameraManager)
                .environmentObject(eventEngine)
                .environmentObject(bridgeClient)
                .environmentObject(streamManager)
                .preferredColorScheme(.dark)
                .onAppear {
                    bridgeClient.onIncomingPayload = { payload in
                        eventEngine.handleIncoming(payload)
                    }
                    UIApplication.shared.isIdleTimerDisabled = true
                }
        }
    }
}