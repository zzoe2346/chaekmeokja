@preconcurrency import AVFoundation
import Foundation
import Vision

/// AVFoundation 카메라 권한.
struct SystemCameraAccess: CameraAccess {
    func authorization() async -> CameraAuthorization {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .authorized
        case .notDetermined: .notDetermined
        case .restricted: .restricted
        default: .denied
        }
    }

    func requestAccess() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .video)
    }
}

/// 뒤 카메라 미리 보기와 사진 찍기. 미리 보기 프레임에서 문서 영역을 찾는다(Vision).
/// 찍은 사진은 메모리로만 넘기고 사진 보관함에 쓰지 않는다(P-CAP-05).
final class CameraController: NSObject, @unchecked Sendable {
    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "com.chaekmeokja.app.camera")
    private var photoContinuation: CheckedContinuation<Data?, Never>?
    private var lastDetection = Date.distantPast
    /// 미리 보기에서 문서를 찾았는지. `queue`에서만 읽고 쓴다.
    private var onDocumentFound: (@MainActor (Bool) -> Void)?

    /// 문서 찾음 알림. 메인 스레드에서 부른다.
    func setOnDocumentFound(_ handler: @escaping @MainActor (Bool) -> Void) {
        queue.async { [self] in onDocumentFound = handler }
    }

    func start() {
        queue.async { [self] in
            if session.inputs.isEmpty { configure() }
            if !session.isRunning { session.startRunning() }
        }
    }

    func stop() {
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    /// 사진 한 장. 실패하면 nil.
    func capture() async -> Data? {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                guard photoContinuation == nil, session.isRunning else {
                    continuation.resume(returning: nil)
                    return
                }
                photoContinuation = continuation
                let settings =
                    photoOutput.availablePhotoCodecTypes.contains(.hevc)
                    ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                    : AVCapturePhotoSettings()
                photoOutput.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .photo
        defer { session.commitConfiguration() }
        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let input = try? AVCaptureDeviceInput(device: device),
            session.canAddInput(input), session.canAddOutput(photoOutput)
        else { return }
        session.addInput(input)
        session.addOutput(photoOutput)
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
    }
}

extension CameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        queue.async { [self] in
            let continuation = photoContinuation
            photoContinuation = nil
            continuation?.resume(returning: error == nil ? photo.fileDataRepresentation() : nil)
        }
    }
}

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection
    ) {
        // 0.5초에 한 번만 찾는다.
        let now = Date()
        guard now.timeIntervalSince(lastDetection) >= 0.5,
            let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer)
        else { return }
        lastDetection = now
        let request = VNDetectDocumentSegmentationRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right)
        try? handler.perform([request])
        let found = (request.results?.first?.confidence ?? 0) > 0.5
        let report = onDocumentFound
        Task { @MainActor in report?(found) }
    }
}
