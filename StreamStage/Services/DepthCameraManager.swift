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
    @Published var edgeSoftness: Float = 0.25
    @Published var isDepthAvailable: Bool = false
    @Published var isRunning: Bool = false
    @Published var statusError: String?

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "streamstage.camera.session", qos: .userInitiated)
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
        req.qualityLevel = .fast
        req.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return req
    }()

    private var isProcessingFrame = false
    private var frameCounter: Int = 0
    private var cachedVisionMask: CIImage?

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
        cachedVisionMask = nil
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

        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        videoOutput.setSampleBufferDelegate(nil, queue: nil)
        synchronizer = nil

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
            let supportedDepth = found.device.activeFormat.supportedDepthDataFormats
            if !supportedDepth.isEmpty, let bestFormat = selectDepthFormat(for: found.device) {
                do {
                    try found.device.lockForConfiguration()
                    defer { found.device.unlockForConfiguration() }
                    found.device.activeDepthDataFormat = bestFormat
                    depthEnabled = true
                } catch {
                    depthEnabled = false
                }
            }
        }

        if let videoConnection = videoOutput.connection(with: .video) {
            if videoConnection.isVideoRotationAngleSupported(90) {
                videoConnection.videoRotationAngle = 90
            }
            if videoConnection.isVideoMirroringSupported {
                videoConnection.automaticallyAdjustsVideoMirroring = false
                videoConnection.isVideoMirrored = (side == .frontTrueDepth)
            }
        }
        if depthEnabled, let depthConnection = depthOutput.connection(with: .depthData) {
            if depthConnection.isVideoRotationAngleSupported(90) {
                depthConnection.videoRotationAngle = 90
            }
            if depthConnection.isVideoMirroringSupported {
                depthConnection.automaticallyAdjustsVideoMirroring = false
                depthConnection.isVideoMirrored = (side == .frontTrueDepth)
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
        return (preferred.isEmpty ? formats : preferred).min(by: {
            CMVideoFormatDescriptionGetDimensions($0.formatDescription).width <
            CMVideoFormatDescriptionGetDimensions($1.formatDescription).width
        })
    }

    private func enqueueFrame(rgbBuffer: CVPixelBuffer, depthData: AVDepthData?) {
        guard !isProcessingFrame else { return }
        isProcessingFrame = true

        let mode = cutoutMode
        let cutoff = depthCutoffMeters
        let feather = max(0.06, edgeSoftness)
        frameCounter += 1
        let refreshVision = (frameCounter % 3 == 1) || (cachedVisionMask == nil)

        processingQueue.async { [weak self] in
            guard let self else { return }
            defer { self.isProcessingFrame = false }

            let rgbImage = CIImage(cvPixelBuffer: rgbBuffer)
            let extent = rgbImage.extent

            var finalMask: CIImage?

            switch mode {
            case .depthAuto:
                finalMask = self.makeGPUDepthMask(from: depthData, targetExtent: extent, cutoff: cutoff, feather: feather)
                    ?? self.getVisionMask(from: rgbBuffer, targetExtent: extent, refresh: refreshVision)
            case .visionOnly:
                finalMask = self.getVisionMask(from: rgbBuffer, targetExtent: extent, refresh: refreshVision)
            case .hybrid:
                let depthMask = self.makeGPUDepthMask(from: depthData, targetExtent: extent, cutoff: cutoff, feather: feather)
                let visionMask = self.getVisionMask(from: rgbBuffer, targetExtent: extent, refresh: refreshVision)
                if let d = depthMask, let v = visionMask {
                    finalMask = d.applyingFilter("CIMultiplyCompositing", parameters: [
                        kCIInputBackgroundImageKey: v
                    ]).cropped(to: extent)
                } else {
                    finalMask = depthMask ?? visionMask
                }
            }

            guard let mask = finalMask else { return }

            let composited = rgbImage.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: CIImage.empty().cropped(to: extent),
                kCIInputMaskImageKey: mask
            ]).cropped(to: extent)

            if let cgImage = self.ciContext.createCGImage(composited, from: extent) {
                DispatchQueue.main.async {
                    self.cutoutImage = cgImage
                }
            }
        }
    }

    /// Полностью GPU-маска глубины (без перебора пикселей в Swift).
    private func makeGPUDepthMask(from depthData: AVDepthData?, targetExtent: CGRect, cutoff: Float, feather: Float) -> CIImage? {
        guard let depthData else { return nil }
        let converted: AVDepthData
        if depthData.depthDataType != kCVPixelFormatType_DepthFloat32 {
            converted = depthData.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32)
        } else {
            converted = depthData
        }

        let depthImage = CIImage(cvPixelBuffer: converted.depthDataMap)
        let dExtent = depthImage.extent
        guard dExtent.width > 0, dExtent.height > 0 else { return nil }

        // Переводим метры глубины в [0..1] маску на GPU:
        // d <= cutoff - feather -> 1.0 (человек), d >= cutoff + feather -> 0.0 (фон)
        let slope = CGFloat(-1.0 / (2.0 * feather))
        let bias = CGFloat((cutoff + feather) / (2.0 * feather))

        let thresholded = depthImage
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: slope, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: slope, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: slope, y: 0, z: 0, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 1)
            ])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
            ])

        let scaleX = targetExtent.width / dExtent.width
        let scaleY = targetExtent.height / dExtent.height
        return thresholded
            .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
            .cropped(to: targetExtent)
    }

    private func getVisionMask(from rgbBuffer: CVPixelBuffer, targetExtent: CGRect, refresh: Bool) -> CIImage? {
        if !refresh, let cached = cachedVisionMask {
            return cached
        }
        let handler = VNImageRequestHandler(cvPixelBuffer: rgbBuffer, orientation: .up, options: [:])
        do {
            try handler.perform([personSegmentationRequest])
            guard let maskPixelBuffer = personSegmentationRequest.results?.first?.pixelBuffer else {
                return cachedVisionMask
            }
            let ciMask = CIImage(cvPixelBuffer: maskPixelBuffer)
            let scaleX = targetExtent.width / ciMask.extent.width
            let scaleY = targetExtent.height / ciMask.extent.height
            let scaled = ciMask
                .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
                .cropped(to: targetExtent)
            cachedVisionMask = scaled
            return scaled
        } catch {
            return cachedVisionMask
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