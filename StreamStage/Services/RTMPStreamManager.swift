import Foundation
import AVFoundation
import CoreMedia
import CoreVideo
import SwiftUI
import HaishinKit

final class RTMPStreamManager: ObservableObject {
    @Published var rtmpURL: String {
        didSet { UserDefaults.standard.set(rtmpURL, forKey: "streamstage.rtmp.url") }
    }
    @Published var streamKey: String {
        didSet { UserDefaults.standard.set(streamKey, forKey: "streamstage.rtmp.key") }
    }
    @Published var bitrateKbps: Int {
        didSet { UserDefaults.standard.set(bitrateKbps, forKey: "streamstage.rtmp.bitrate") }
    }

    @Published var isLive: Bool = false
    @Published var isConnecting: Bool = false
    @Published var statusText: String = "Оффлайн"
    @Published var liveSeconds: Int = 0

    private let connection = RTMPConnection()
    private lazy var stream = RTMPStream(connection: connection)
    private var frameTimer: Timer?
    private var durationTimer: Timer?
    private var pixelBufferPool: CVPixelBufferPool?
    private let videoSize = CGSize(width: 720, height: 1280)
    private let fps: Int32 = 24
    private var frameCount: Int64 = 0

    var frameProvider: (() -> CGImage?)?

    init() {
        self.rtmpURL = UserDefaults.standard.string(forKey: "streamstage.rtmp.url") ?? "rtmp://live.twitch.tv/app"
        self.streamKey = UserDefaults.standard.string(forKey: "streamstage.rtmp.key") ?? ""
        let savedBitrate = UserDefaults.standard.integer(forKey: "streamstage.rtmp.bitrate")
        self.bitrateKbps = savedBitrate > 0 ? savedBitrate : 3500
    }

    func toggleStream() {
        if isLive || isConnecting {
            stopStream()
        } else {
            startStream()
        }
    }

    func startStream() {
        let trimmedURL = rtmpURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedKey = streamKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty, !trimmedKey.isEmpty else {
            statusText = "Укажите RTMP URL и Stream Key"
            return
        }

        isConnecting = true
        statusText = "Подключение..."

        configureStreamSettings()
        connection.removeEventListener(.rtmpStatus, selector: #selector(rtmpStatusHandler), observer: self)
        connection.addEventListener(.rtmpStatus, selector: #selector(rtmpStatusHandler), observer: self)
        connection.connect(trimmedURL)
    }

    func stopStream() {
        frameTimer?.invalidate()
        frameTimer = nil
        durationTimer?.invalidate()
        durationTimer = nil
        stream.close()
        connection.close()
        connection.removeEventListener(.rtmpStatus, selector: #selector(rtmpStatusHandler), observer: self)

        DispatchQueue.main.async {
            self.isLive = false
            self.isConnecting = false
            self.liveSeconds = 0
            self.statusText = "Оффлайн"
        }
    }

    private func configureStreamSettings() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth, .mixWithOthers])
        try? session.setActive(true)

        if let mic = AVCaptureDevice.default(for: .audio) {
            stream.attachAudio(mic)
        }

        stream.frameRate = Double(fps)
        stream.videoSettings.videoSize = videoSize
        stream.videoSettings.bitRate = bitrateKbps * 1000
        stream.videoSettings.maxKeyFrameIntervalDuration = 2
        stream.audioSettings.bitRate = 128 * 1000
    }

    @objc private func rtmpStatusHandler(_ notification: Notification) {
        let e = Event.from(notification)
        guard let data = e.data as? ASObject,
              let code = data["code"] as? String else { return }

        DispatchQueue.main.async {
            switch code {
            case RTMPConnection.Code.connectSuccess.rawValue:
                self.isConnecting = false
                self.isLive = true
                self.liveSeconds = 0
                self.frameCount = 0
                self.statusText = "В ЭФИРЕ"
                self.stream.publish(self.streamKey.trimmingCharacters(in: .whitespacesAndNewlines))
                self.startFramePump()
            case RTMPConnection.Code.connectFailed.rawValue,
                 RTMPConnection.Code.connectClosed.rawValue:
                self.stopStream()
                self.statusText = "Соединение закрыто"
            default:
                break
            }
        }
    }

    private func startFramePump() {
        frameTimer?.invalidate()
        durationTimer?.invalidate()

        durationTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, self.isLive else { return }
            self.liveSeconds += 1
        }

        let interval = 1.0 / Double(fps)
        frameTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            guard let self, self.isLive, let image = self.frameProvider?() else { return }
            self.pushCGImage(image)
        }
    }

    private func pushCGImage(_ cgImage: CGImage) {
        guard let pixelBuffer = makePixelBuffer(from: cgImage) else { return }
        var videoInfo: CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescriptionOut: &videoInfo
        ) == noErr, let formatDesc = videoInfo else { return }

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: fps),
            presentationTimeStamp: CMTime(value: frameCount, timescale: fps),
            decodeTimeStamp: .invalid
        )
        frameCount += 1

        var sampleBuffer: CMSampleBuffer?
        if CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescription: formatDesc,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        ) == noErr, let sb = sampleBuffer {
            stream.append(sb)
        }
    }

    private func makePixelBuffer(from cgImage: CGImage) -> CVPixelBuffer? {
        let w = Int(videoSize.width)
        let h = Int(videoSize.height)
        if pixelBufferPool == nil {
            let attrs: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: w,
                kCVPixelBufferHeightKey as String: h,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:]
            ]
            CVPixelBufferPoolCreate(kCFAllocatorDefault, nil, attrs as CFDictionary, &pixelBufferPool)
        }

        guard let pool = pixelBufferPool else { return nil }
        var bufferOut: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &bufferOut) == kCVReturnSuccess,
              let pixelBuffer = bufferOut else { return nil }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: base,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }

        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
        return pixelBuffer
    }
}