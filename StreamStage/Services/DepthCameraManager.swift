import Foundation
import AVFoundation
import CoreImage
import Vision
import SwiftUI

enum CutoutMode: String, CaseIterable, Identifiable {
    case depthAuto = "depth_auto"
    case visionOnly = "vision_only"
    case hybrid = "hybrid"

    var id: String { rawValue }

    var shortName: String {
        switch self {
        case .depthAuto: return "Depth"
        case .visionOnly: return "AI Vision"
        case .hybrid: return "Hybrid"
        }
    }
}

enum CameraSide: String {
    case frontTrueDepth
    case backLiDAR

    var label: String {
        switch self {
        case .frontTrueDepth: return "Фронт · TrueDepth"
        case .backLiDAR: return "Задняя · LiDAR"
        }
    }
}

final class DepthCameraManager: NSObject, ObservableObject {
    @Published var cutoutImage: CGImage?
    @Published var activeCamera: CameraSide = .frontTrueDepth
    @Published var activeSensorLabel: String = "Инициализация..."
    @Published var cutoutMode: CutoutMode = .hybrid
    @Published var depthCutoffMeters: Float = 1.9
    @Published var edgeSoftness: Float = 0.22
    @Published var isDepthAvailable: Bool = false
    @Published var isRunning: Bool = false
    @Published var statusError: String?

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "streamstage.camera.session", qos: .userInteractive)
    private let processingQueue = DispatchQueue(label: "streamstage.camera.processing", qos: .userInteractive)
    private let videoOutput = AVCaptureVideoDataOutput()
    private let depthOutput = AVCaptureDepthDataOutput()
    private var synchronizer: AVCaptureDataOutputSynchronizer?

    private let ciContext = CIContext(options: [
        .useSoftwareRenderer: false,
        .cacheIntermediates: false
    ])

    private let personSegmentationRequest: VNGeneratePersonSegmentationRequest = {
        let req = VNGeneratePersonSegmentationRequest()
        req.qualityLevel = .balanced
        req.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return req
    }()

    private var isProcessingFrame: Bool = false
    private let processingLock = NSLock()
    private var maskBytesBuffer: [UInt8] = []

    override init() {
        super.init()
    }

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            guard let self else { return }
            if granted {
                self.sessionQueue.async {
                    self.configureSession(for: self.activeCamera)
                }
            } else {
                DispatchQueue.main.async {
                    self.statusError = "Нет доступа к камере. Разрешите доступ в Настройках."
                    self.activeSensorLabel = "Камера заблокирована"
                }
            }
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning {
                self.session.stopRunning()
            }
            DispatchQueue.main.async {
                self.isRunning = false
            }
        }
    }

    func toggleCamera() {
        let next: CameraSide = (activeCamera == .frontTrueDepth) ? .backLiDAR : .frontTrueDepth
        DispatchQueue.main.async {
            self.activeCamera = next
        }
        sessionQueue.async {
            self.configureSession(for: next)
        }
    }

    private func discoverDevice(for side: CameraSide) -> (device: AVCaptureDevice, sensorName: String, hasDepth: Bool)? {
        if side == .frontTrueDepth {
            if let trueDepth = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInTrueDepthCamera],
                mediaType: .video,
                position: .front
            ).devices.first {
                return (trueDepth, "TrueDepth (фронт)", true)
            }
            if let fallbackFront = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) {
                return (fallbackFront, "Фронтальная (Vision)", false)
            }
        } else {
            if let lidar = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInLiDARDepthCamera],
                mediaType: .video,
                position: .back
            ).devices.first {
                return (lidar, "LiDAR (задняя)", true)
            }
            if let dual = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInDualWideCamera, .builtInDualCamera, .builtInTripleCamera],
                mediaType: .video,
                position: .back
            ).devices.first {
                return (dual, "Задняя Depth", true)
            }
            if let fallbackBack = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) {
                return (fallbackBack, "Задняя (Vision)", false)
            }
        }
        return nil
    }

    private func configureSession(for side: CameraSide) {
        session.beginConfiguration()

        if session.canSetSessionPreset(.hd1280x720) {
            session.sessionPreset = .hd1280x720
        } else if session.canSetSessionPreset(.high) {
            session.sessionPreset = .high
        }

        videoOutput.setSampleBufferDelegate(nil, queue: nil)
        synchronizer?.setDelegate(nil, queue: nil)
        synchronizer = nil

        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }

        guard let found = discoverDevice(for: side) else {
            session.commitConfiguration()
            DispatchQueue.main.async {
                self.statusError = "Камера не найдена на этом устройстве."
                self.activeSensorLabel = "Нет камеры"
            }
            return
        }

        do {
            let input = try AVCaptureDeviceInput(device: found.device)
            if session.canAddInput(input) {
                session.addInput(input)
            }
        } catch {
            session.commitConfiguration()
            DispatchQueue.main.async {
                self.statusError = "Ошибка камеры: \(error.localizedDescription)"
            }
            return
        }

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }

        var depthEnabled = false
        if found.hasDepth && session.canAddOutput(depthOutput) {
            depthOutput.isFilteringEnabled = true
            depthOutput.alwaysDiscardsLateDepthData = true
            session.addOutput(depthOutput)
            depthEnabled = !found.device.activeFormat.supportedDepthDataFormats.isEmpty
            if depthEnabled, let bestFormat = selectDepthFormat(for: found.device) {
                do {
                    try found.device.lockForConfiguration()
                    defer { found.device.unlockForConfiguration() }
                    found.device.activeDepthDataFormat = bestFormat
                } catch {
                    depthEnabled = false
                }
            }
        }

        let mirror = (side == .frontTrueDepth)
        if let videoConnection = videoOutput.connection(with: .video) {
            if videoConnection.isVideoRotationAngleSupported(90) {
                videoConnection.videoRotationAngle = 90
            }
            if videoConnection.isVideoMirroringSupported {
                videoConnection.automaticallyAdjustsVideoMirroring = false
                videoConnection.isVideoMirrored = mirror
            }
        }
        if depthEnabled, let depthConnection = depthOutput.connection(with: .depthData) {
            if depthConnection.isVideoRotationAngleSupported(90) {
                depthConnection.videoRotationAngle = 90
            }
            if depthConnection.isVideoMirroringSupported {
                depthConnection.automaticallyAdjustsVideoMirroring = false
                depthConnection.isVideoMirrored = mirror
            }
        }

        if depthEnabled {
            let sync = AVCaptureDataOutputSynchronizer(dataOutputs: [videoOutput, depthOutput])
            sync.setDelegate(self, queue: sessionQueue)
            synchronizer = sync
        } else {
            videoOutput.setSampleBufferDelegate(self, queue: sessionQueue)
        }

        session.commitConfiguration()
        if !session.isRunning {
            session.startRunning()
        }

        DispatchQueue.main.async {
            self.statusError = nil
            self.isDepthAvailable = depthEnabled
            self.activeSensorLabel = found.sensorName
            self.isRunning = true
        }
    }

    private func selectDepthFormat(for device: AVCaptureDevice) -> AVCaptureDevice.Format? {
        let formats = device.activeFormat.supportedDepthDataFormats
        let preferred = formats.filter {
            CMFormatDescriptionGetMediaSubType($0.formatDescription) == kCVPixelFormatType_DepthFloat32
        }
        let pool = preferred.isEmpty ? formats : preferred
        return pool.max(by: {
            CMVideoFormatDescriptionGetDimensions($0.formatDescription).width <
            CMVideoFormatDescriptionGetDimensions($1.formatDescription).width
        })
    }

    private func enqueueFrame(rgbBuffer: CVPixelBuffer, depthData: AVDepthData?) {
        processingLock.lock()
        if isProcessingFrame {
            processingLock.unlock()
            return
        }
        isProcessingFrame = true
        processingLock.unlock()

        let mode = cutoutMode
        let cutoff = depthCutoffMeters
        let softness = edgeSoftness

        processingQueue.async { [weak self] in
            guard let self else { return }
            defer {
                self.processingLock.lock()
                self.isProcessingFrame = false
                self.processingLock.unlock()
            }
            self.processFrame(
                rgbBuffer: rgbBuffer,
                depthData: depthData,
                mode: mode,
                cutoff: cutoff,
                softness: softness
            )
        }
    }

    private func processFrame(
        rgbBuffer: CVPixelBuffer,
        depthData: AVDepthData?,
        mode: CutoutMode,
        cutoff: Float,
        softness: Float
    ) {
        let rgbImage = CIImage(cvPixelBuffer: rgbBuffer)
        let extent = rgbImage.extent

        var finalMask: CIImage?

        switch mode {
        case .depthAuto:
            if let depthMask = makeDepthMask(from: depthData, targetExtent: extent, cutoff: cutoff, softness: softness) {
                finalMask = depthMask
            } else {
                finalMask = makeVisionMask(from: rgbBuffer, targetExtent: extent)
            }
        case .visionOnly:
            finalMask = makeVisionMask(from: rgbBuffer, targetExtent: extent)
        case .hybrid:
            let depthMask = makeDepthMask(from: depthData, targetExtent: extent, cutoff: cutoff, softness: softness)
            let visionMask = makeVisionMask(from: rgbBuffer, targetExtent: extent)
            if let d = depthMask, let v = visionMask {
                if let blend = CIFilter(name: "CIMultiplyCompositing") {
                    blend.setValue(d, forKey: kCIInputImageKey)
                    blend.setValue(v, forKey: kCIInputBackgroundImageKey)
                    finalMask = blend.outputImage?.cropped(to: extent) ?? v
                } else {
                    finalMask = v
                }
            } else {
                finalMask = depthMask ?? visionMask
            }
        }

        guard let mask = finalMask else { return }

        let clearBG = CIImage.empty().cropped(to: extent)
        let composited: CIImage
        if let filter = CIFilter(name: "CIBlendWithMask") {
            filter.setValue(rgbImage, forKey: kCIInputImageKey)
            filter.setValue(clearBG, forKey: kCIInputBackgroundImageKey)
            filter.setValue(mask, forKey: kCIInputMaskImageKey)
            composited = filter.outputImage?.cropped(to: extent) ?? rgbImage
        } else {
            composited = rgbImage
        }

        if let cgImage = ciContext.createCGImage(composited, from: extent) {
            DispatchQueue.main.async {
                self.cutoutImage = cgImage
            }
        }
    }

    private func makeDepthMask(
        from depthData: AVDepthData?,
        targetExtent: CGRect,
        cutoff: Float,
        softness: Float
    ) -> CIImage? {
        guard let depthData else { return nil }
        let converted: AVDepthData = (depthData.depthDataType == kCVPixelFormatType_DepthFloat32)
            ? depthData
            : depthData.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32)

        let depthBuffer = converted.depthDataMap
        let width = CVPixelBufferGetWidth(depthBuffer)
        let height = CVPixelBufferGetHeight(depthBuffer)
        let pixelCount = width * height
        guard pixelCount > 0 else { return nil }

        if maskBytesBuffer.count != pixelCount {
            maskBytesBuffer = [UInt8](repeating: 0, count: pixelCount)
        }

        CVPixelBufferLockBaseAddress(depthBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(depthBuffer, .readOnly) }

        guard let base = CVPixelBufferGetBaseAddress(depthBuffer) else { return nil }
        let floatPtr = base.assumingMemoryBound(to: Float.self)
        let rowStride = CVPixelBufferGetBytesPerRow(depthBuffer) / MemoryLayout<Float>.size

        let feather = max(0.05, softness)
        let nearEdge = cutoff - feather
        let farEdge = cutoff + feather
        let invSpan = 255.0 / (2.0 * feather)

        maskBytesBuffer.withUnsafeMutableBufferPointer { dst in
            guard let outBase = dst.baseAddress else { return }
            for y in 0..<height {
                let row = floatPtr.advanced(by: y * rowStride)
                let outRow = outBase.advanced(by: y * width)
                for x in 0..<width {
                    let d = row[x]
                    if !d.isFinite || d <= 0.05 {
                        outRow[x] = 0
                    } else if d <= nearEdge {
                        outRow[x] = 255
                    } else if d >= farEdge {
                        outRow[x] = 0
                    } else {
                        let v = (farEdge - d) * invSpan
                        outRow[x] = v <= 0 ? 0 : (v >= 255 ? 255 : UInt8(v))
                    }
                }
            }
        }

        let data = Data(maskBytesBuffer)
        guard let provider = CGDataProvider(data: data as CFData),
              let cgMask = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) else { return nil }

        let ciMask = CIImage(cgImage: cgMask)
        let scaleX = targetExtent.width / ciMask.extent.width
        let scaleY = targetExtent.height / ciMask.extent.height
        return ciMask
            .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
            .clampedToExtent()
            .applyingGaussianBlur(sigma: 1.4)
            .cropped(to: targetExtent)
    }

    private func makeVisionMask(from rgbBuffer: CVPixelBuffer, targetExtent: CGRect) -> CIImage? {
        let handler = VNImageRequestHandler(cvPixelBuffer: rgbBuffer, orientation: .up, options: [:])
        do {
            try handler.perform([personSegmentationRequest])
            guard let maskPixelBuffer = personSegmentationRequest.results?.first?.pixelBuffer else {
                return nil
            }
            let ciMask = CIImage(cvPixelBuffer: maskPixelBuffer)
            let scaleX = targetExtent.width / ciMask.extent.width
            let scaleY = targetExtent.height / ciMask.extent.height
            return ciMask
                .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
                .cropped(to: targetExtent)
        } catch {
            return nil
        }
    }
}

extension DepthCameraManager: AVCaptureDataOutputSynchronizerDelegate {
    func dataOutputSynchronizer(
        _ synchronizer: AVCaptureDataOutputSynchronizer,
        didOutput synchronizedDataCollection: AVCaptureSynchronizedDataCollection
    ) {
        guard let syncedVideo = synchronizedDataCollection.synchronizedData(for: videoOutput) as? AVCaptureSynchronizedSampleBufferData,
              !syncedVideo.sampleBufferWasDropped,
              let rgbBuffer = CMSampleBufferGetImageBuffer(syncedVideo.sampleBuffer) else { return }

        var depthData: AVDepthData?
        if let syncedDepth = synchronizedDataCollection.synchronizedData(for: depthOutput) as? AVCaptureSynchronizedDepthData,
           !syncedDepth.depthDataWasDropped {
            depthData = syncedDepth.depthData
        }

        enqueueFrame(rgbBuffer: rgbBuffer, depthData: depthData)
    }
}

extension DepthCameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let rgbBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        enqueueFrame(rgbBuffer: rgbBuffer, depthData: nil)
    }
}