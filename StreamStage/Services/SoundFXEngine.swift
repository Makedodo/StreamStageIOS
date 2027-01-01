import Foundation
import AVFoundation

/// Синтезатор базовых звуковых эффектов (работает без внешних аудиофайлов).
final class SoundFXEngine {
    static let shared = SoundFXEngine()

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sampleRate: Double = 44100.0
    private var isConfigured = false

    private init() {}

    private func configureIfNeeded() {
        guard !isConfigured else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        try? engine.start()
        isConfigured = true
    }

    func play(for action: EventActionType) {
        configureIfNeeded()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }

        let duration: Double
        let generator: (Double, Double) -> Float

        switch action {
        case .fallIntoHole:
            duration = 0.9
            generator = { t, p in
                let freq = 620.0 * pow(0.14, p)
                let env = sin(p * .pi)
                return Float(sin(2.0 * .pi * freq * t) * env * 0.45)
            }
        case .glassSmash:
            duration = 0.45
            generator = { _, p in
                let noise = Float.random(in: -1...1)
                let env = Float(pow(1.0 - p, 2.2))
                return noise * env * 0.5
            }
        case .meteorShower, .shake:
            duration = 0.8
            generator = { t, p in
                let low = sin(2.0 * .pi * (65.0 - 25.0 * p) * t)
                let rumble = Double.random(in: -0.6...0.6)
                return Float((low * 0.65 + rumble * 0.35) * (1.0 - p) * 0.5)
            }
        case .spinZoom:
            duration = 0.55
            generator = { t, p in
                let freq = 220.0 + 480.0 * sin(p * .pi)
                return Float(sin(2.0 * .pi * freq * t) * sin(p * .pi) * 0.3)
            }
        case .colorFlash:
            duration = 0.25
            generator = { t, p in
                return Float(sin(2.0 * .pi * 920.0 * t) * (1.0 - p) * 0.25)
            }
        case .heartBurst:
            duration = 0.32
            generator = { t, p in
                let freq = p < 0.5 ? 587.33 : 880.0
                return Float(sin(2.0 * .pi * freq * t) * (1.0 - p) * 0.22)
            }
        case .emperorBanner:
            duration = 0.7
            generator = { t, p in
                let f1 = sin(2.0 * .pi * 261.63 * t)
                let f2 = sin(2.0 * .pi * 329.63 * t)
                let f3 = sin(2.0 * .pi * 392.00 * t)
                let env = min(1.0, p * 8.0) * pow(1.0 - p, 1.3)
                return Float((f1 + f2 + f3) / 3.0 * env * 0.4)
            }
        }

        let frameCount = AVAudioFrameCount(duration * sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount
        guard let channel = buffer.floatChannelData?[0] else { return }

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let p = Double(i) / Double(frameCount)
            channel[i] = generator(t, p)
        }

        if !player.isPlaying {
            player.play()
        }
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
    }
}
