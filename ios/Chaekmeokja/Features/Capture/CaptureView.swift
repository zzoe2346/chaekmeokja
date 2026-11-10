@preconcurrency import AVFoundation
import DesignSystem
import SwiftUI

/// 촬영(S06, `v2-Capture`·`v2-CaptureBlur`·`v2-CameraDenied`·`v2-PhotoLimit`).
struct CaptureView: View {
    @State private var model: CaptureModel
    @State private var camera = CameraController()
    @State private var documentQuad: DocumentQuad?
    @State private var isTorchOn = false
    /// 사진을 받는 중. 셔터를 두 번 눌러도 한 장씩(모델의 처리 중 표시 전 틈을 막음).
    @State private var isCapturing = false

    init(model: CaptureModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if model.isDenied {
                denied
            } else if model.isPreviewing {
                // 카메라 앱처럼 위아래 검은 띠에 조작을 모으고, 미리 보기는 가운데에 둔다.
                // 밝은 종이 위에서도 버튼과 글자가 묻히지 않는다(HIG Materials).
                VStack(spacing: 0) {
                    topBar
                    CameraPreview(session: camera.session, quad: documentQuad)
                        .clipped()
                        .overlay(alignment: .bottom) { previewOverlay }
                    bottomBar
                }
            }
        }
        .task {
            await model.onAppear()
            if model.isPreviewing {
                camera.setOnDocument { quad in
                    let wasFound = documentQuad != nil
                    documentQuad = quad
                    if quad != nil, !wasFound {
                        AccessibilityNotification.Announcement("페이지를 찾았어요").post()
                    }
                }
                camera.start()
            }
        }
        .onDisappear { camera.stop() }
        .task(id: model.card) {
            // 썸네일 카드가 떠 있는 동안 시간을 보고 확정한다.
            while model.card == .thumbnail, !Task.isCancelled {
                await model.tick()
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        .alert(
            model.photoLimitText,
            isPresented: Binding(get: { model.showsPhotoLimit }, set: { if !$0 { model.dismissPhotoLimit() } })
        ) {
            Button("닫기", role: .cancel) { model.dismissPhotoLimit() }
            Button("독서 끝") { Task { await model.endReadingFromLimit() } }
        }
    }

    private var denied: some View {
        VStack(spacing: DSSpacing.s4) {
            Image(systemName: "camera.fill")
                .font(.largeTitle)
                .foregroundStyle(.white)
            Text("카메라를 쓸 수 없어요")
                .font(.headline)
                .foregroundStyle(.white)
            Button("설정 열기") { model.openSettings() }
                .dsPrimary()
            Button("닫기") { Task { await model.close() } }
                .dsSecondary()
        }
        .padding(DSSpacing.s4)
    }

    /// 위 띠: 닫기, 책 제목과 사진 수, 손전등.
    private var topBar: some View {
        // 가까운 유리 버튼은 한 컨테이너로 묶어 같이 그린다(HIG Materials, design-system.md Liquid Glass).
        GlassEffectContainer {
            topBarContent
        }
    }

    private var topBarContent: some View {
        HStack(spacing: DSSpacing.s3) {
            // role: .close는 툴바 밖에서 "닫기" 글자를 그려 원 안에 눌린다. 기호를 직접 넣는다.
            Button {
                Task { await model.close() }
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .accessibilityLabel("닫기")
            VStack(spacing: 2) {
                if let title = model.bookTitle {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                }
                Text(model.headerDetail)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            if camera.hasTorch {
                Button {
                    isTorchOn.toggle()
                    camera.setTorch(isTorchOn)
                } label: {
                    Image(systemName: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                        .font(.body.weight(.semibold))
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .accessibilityLabel("손전등")
                .accessibilityValue(isTorchOn ? "켬" : "끔")
            } else {
                // 가운데 글자가 한쪽으로 쏠리지 않게 닫기 버튼만큼 비운다.
                Color.clear.frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
            }
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.vertical, DSSpacing.s2)
    }

    /// 미리 보기 아래쪽: 페이지 찾음, 안내 문구, 썸네일·흐림 카드.
    private var previewOverlay: some View {
        VStack(spacing: DSSpacing.s2) {
            if let message = model.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.white)
            } else if model.card == nil {
                Text(documentQuad == nil ? "표시한 쪽이 다 들어오게 맞춰 주세요" : "페이지를 찾았어요")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, DSSpacing.s3)
                    .padding(.vertical, DSSpacing.s1)
                    .background(.black.opacity(0.35), in: .capsule)
            }
            if let card = model.card {
                cardView(card)
            }
        }
        .padding(.bottom, DSSpacing.s3)
    }

    /// 아래 띠: 셔터.
    private var bottomBar: some View {
        Button {
            guard !isCapturing else { return }
            isCapturing = true
            Task {
                defer { isCapturing = false }
                guard let data = await camera.capture() else { return }
                await model.shutter(data)
            }
        } label: {
            Circle()
                .fill(.white)
                .frame(width: 72, height: 72)
                .overlay(Circle().stroke(.white.opacity(0.5), lineWidth: 4).padding(-6))
        }
        .accessibilityLabel("찍기")
        // 찍힌 순간을 손으로 느끼게 한다.
        .sensoryFeedback(.impact(weight: .medium), trigger: isCapturing) { _, new in new }
        .disabled(!model.isShutterEnabled || isCapturing)
        .opacity(model.isShutterEnabled && !isCapturing ? 1 : 0.4)
        .frame(maxWidth: .infinity)
        .padding(.vertical, DSSpacing.s4)
    }

    @ViewBuilder
    private func cardView(_ card: CaptureCard) -> some View {
        HStack(spacing: DSSpacing.s3) {
            if let data = model.cardImage, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 56, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm))
            }
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                switch card {
                case .thumbnail:
                    Text("저장할게요").font(.subheadline.weight(.semibold))
                    TimelineView(.animation) { _ in
                        ProgressView(value: model.thumbnailProgress)
                    }
                    Button("다시 찍기") { model.retake() }
                        .font(.footnote)
                        // 글자만 있는 단추도 누르는 높이 44pt는 지킨다(H-05).
                        .frame(minHeight: DSSpacing.tapMin)
                        .contentShape(.rect)
                case .blur:
                    Text("흐리게 찍혔어요").font(.subheadline.weight(.semibold))
                    Text("다시 찍을까요?").font(.footnote).foregroundStyle(DSColor.inkSecondary)
                    HStack {
                        Button("그대로 쓰기") { Task { await model.useAnyway() } }
                            .dsSecondary()
                        Button("다시 찍기") { model.retake() }
                            .dsPrimary()
                    }
                }
            }
        }
        .padding(DSSpacing.s3)
        .background(DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.lg))
        .padding(.horizontal, DSSpacing.s4)
    }
}

/// AVCaptureVideoPreviewLayer를 SwiftUI에. 찾은 문서 모서리를 미리 보기 위에 그린다.
private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let quad: DocumentQuad?

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.quad = quad
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        private let outline = CAShapeLayer()

        var quad: DocumentQuad? {
            didSet { drawOutline() }
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            outline.fillColor = UIColor.clear.cgColor
            outline.strokeColor = UIColor(DSColor.brand).cgColor
            outline.lineWidth = 3
            outline.lineJoin = .round
            layer.addSublayer(outline)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func layoutSubviews() {
            super.layoutSubviews()
            outline.frame = bounds
            drawOutline()
        }

        /// 캡처 장치 좌표를 미리 보기 좌표로 옮겨 네 모서리를 잇는다. 못 찾으면 지운다.
        private func drawOutline() {
            guard let quad else {
                outline.path = nil
                return
            }
            let points = quad.points.map { previewLayer.layerPointConverted(fromCaptureDevicePoint: $0) }
            let path = UIBezierPath()
            path.move(to: points[0])
            for point in points.dropFirst() { path.addLine(to: point) }
            path.close()
            outline.path = path.cgPath
        }
    }
}
