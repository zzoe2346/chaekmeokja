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
final class CameraController: NSObject, CameraSetup, @unchecked Sendable {
    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "com.chaekmeokja.app.camera")
    private var photoContinuation: CheckedContinuation<Data?, Never>?
    private var lastDetection = Date.distantPast
    /// 미리 보기에서 찾은 문서의 네 모서리. `queue`에서만 읽고 쓴다.
    private var onDocument: (@MainActor (DocumentQuad?) -> Void)?
    private var device: AVCaptureDevice?

    /// 문서 찾음 알림. 못 찾으면 nil. 메인 스레드에서 부른다.
    func setOnDocument(_ handler: @escaping @MainActor (DocumentQuad?) -> Void) {
        queue.async { [self] in onDocument = handler }
    }

    /// 뒤 카메라에 손전등이 있는지.
    var hasTorch: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)?.hasTorch ?? false
    }

    /// 손전등 켜기, 끄기. 기기가 없거나 잠글 수 없으면 아무것도 하지 않는다.
    func setTorch(_ on: Bool) {
        queue.async { [self] in
            guard let device, device.hasTorch, (try? device.lockForConfiguration()) != nil else { return }
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
        }
    }

    /// 뒤 카메라 입력과 출력을 붙인다. 이미 붙었으면 그대로. 기기가 없거나(시뮬레이터) 붙일 수 없으면 false.
    func configure() async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                if session.inputs.isEmpty { configureSession() }
                continuation.resume(returning: !session.inputs.isEmpty)
            }
        }
    }

    func start() {
        queue.async { [self] in
            if session.inputs.isEmpty { configureSession() }
            // 카메라가 없으면(시뮬레이터) 켜지 않는다. 빈 세션을 켜면 실패하며 미리 보기 연결이 메인 스레드를 오래 막는다.
            guard !session.inputs.isEmpty else { return }
            if !session.isRunning { session.startRunning() }
        }
    }

    func stop() {
        setTorch(false)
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

    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .photo
        defer { session.commitConfiguration() }
        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let input = try? AVCaptureDeviceInput(device: device),
            session.canAddInput(input), session.canAddOutput(photoOutput)
        else { return }
        session.addInput(input)
        self.device = device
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
        // 센서 방향 그대로 찾는다. 그래야 모서리를 캡처 장치 좌표로 바로 옮겨 미리 보기 위에 그릴 수 있다.
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up)
        try? handler.perform([request])
        let quad = request.results?.first.flatMap { observation in
            observation.confidence > 0.5 ? DocumentQuad(observation) : nil
        }
        let report = onDocument
        Task { @MainActor in report?(quad) }
    }
}

/// 찾은 문서의 네 모서리. 캡처 장치 좌표(센서 방향, 0~1, 왼쪽 위가 원점)다.
/// 미리 보기 레이어의 `layerPointConverted(fromCaptureDevicePoint:)`로 화면 좌표가 된다.
struct DocumentQuad: Equatable, Sendable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint

    /// Vision 좌표(왼쪽 아래가 원점)를 캡처 장치 좌표(왼쪽 위가 원점)로 뒤집는다.
    init(_ observation: VNRectangleObservation) {
        func flip(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x, y: 1 - point.y) }
        topLeft = flip(observation.topLeft)
        topRight = flip(observation.topRight)
        bottomRight = flip(observation.bottomRight)
        bottomLeft = flip(observation.bottomLeft)
    }

    var points: [CGPoint] { [topLeft, topRight, bottomRight, bottomLeft] }
}
