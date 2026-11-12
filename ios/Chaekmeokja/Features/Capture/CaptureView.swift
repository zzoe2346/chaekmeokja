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
                    // 확인 카드가 뜨면 미리 보기 자리에 찍은 사진을 크게 보이고, 아래 띠가 카드로 바뀐다.
                    CameraPreview(session: camera.session, quad: documentQuad)
                        .clipped()
                        .overlay {
                            if model.card == .thumbnail { capturedPhoto }
                        }
                        .overlay(alignment: .bottom) { previewOverlay }
                    if model.card == .thumbnail {
                        confirmSheet
                    } else {
                        bottomBar
                    }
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
        .fullScreenCover(
            isPresented: Binding(get: { model.showsOriginal }, set: { if !$0 { model.closeOriginal() } })
        ) { originalViewer }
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
            if model.savedHere > 0 {
                // 이 화면에서 한 장 이상 저장했으면 "완료"로 독서 화면에 간다.
                Button("완료") { Task { await model.close() } }
                    .font(.body.weight(.semibold))
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
            } else {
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
            }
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
            if model.card == .blur {
                blurCard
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

    /// 미리 보기 자리를 덮는 찍은 사진. 누르면 원본 보기(CAP-09).
    private var capturedPhoto: some View {
        ZStack {
            Color.black.opacity(0.85)
            if let data = model.cardImage, let image = UIImage(data: data) {
                Button {
                    model.openOriginal()
                } label: {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: DSRadius.lg))
                        .overlay(alignment: .bottomTrailing) {
                            Label("크게 보기", systemImage: "arrow.up.left.and.arrow.down.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, DSSpacing.s3)
                                .padding(.vertical, DSSpacing.s1 + 2)
                                .background(.black.opacity(0.6), in: .capsule)
                                .padding(DSSpacing.s2)
                        }
                }
                .buttonStyle(.plain)
                .padding(DSSpacing.s4)
                .accessibilityLabel("찍은 사진 크게 보기")
            }
        }
    }

    /// 흐리지 않은 사진: 아래 띠 자리의 카드. 완료(주 버튼), 다시 찍기, 다음 쪽.
    private var confirmSheet: some View {
        VStack(spacing: DSSpacing.s4) {
            VStack(spacing: DSSpacing.s1) {
                Text("잘 찍혔어요")
                    .font(.title3.weight(.semibold))
                Text(model.pendingDetail)
                    .font(.subheadline)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .foregroundStyle(DSColor.ink)
            .accessibilityElement(children: .combine)
            confirmButtons(onPhoto: false)
        }
        .padding(.top, DSSpacing.s6 - 4)
        .padding(.horizontal, DSSpacing.s4)
        .padding(.bottom, DSSpacing.s2)
        .frame(maxWidth: .infinity)
        .background {
            // 홈 표시줄 아래 화면 끝까지 카드 색을 잇는다.
            UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24)
                .fill(DSColor.surface)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    /// 완료를 가로로 길게, 그 아래 다시 찍기와 다음 쪽. 다시 찍기 모드는 다음 쪽이 없다.
    /// 원본 보기에서는 사진 위라 흰 버튼과 유리 버튼. 원본 보기를 닫는 일은 모델이 한다(저장 실패면 남는다).
    private func confirmButtons(onPhoto: Bool) -> some View {
        VStack(spacing: DSSpacing.s2) {
            Button {
                Task { await model.saveAndFinish() }
            } label: {
                Text("완료").frame(maxWidth: .infinity)
            }
            .modifier(ConfirmButtonStyle(kind: onPhoto ? .primaryOnPhoto : .primary))
            HStack(spacing: DSSpacing.s2) {
                Button {
                    model.retake()
                } label: {
                    Text("다시 찍기").frame(maxWidth: .infinity)
                }
                .modifier(ConfirmButtonStyle(kind: onPhoto ? .secondaryOnPhoto : .secondary))
                if model.showsNextPage {
                    Button {
                        Task { await model.saveAndNext() }
                    } label: {
                        Text("다음 쪽").frame(maxWidth: .infinity)
                    }
                    .modifier(ConfirmButtonStyle(kind: onPhoto ? .secondaryOnPhoto : .secondary))
                }
            }
        }
    }

    /// 확인 카드 사진의 원본. 두 손가락 확대, 닫기, 같은 버튼.
    private var originalViewer: some View {
        CapturedPhotoViewer(data: model.cardImage, message: model.message) {
            model.closeOriginal()
        } actions: {
            confirmButtons(onPhoto: true)
        }
    }

    private var blurCard: some View {
        HStack(spacing: DSSpacing.s3) {
            if let data = model.cardImage, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 56, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm))
            }
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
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
        .padding(DSSpacing.s3)
        .background(DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.lg))
        .padding(.horizontal, DSSpacing.s4)
    }
}

/// 확인 카드 버튼 모양. 카드 위는 검정 캡슐과 회색 캡슐, 원본 사진 위는 흰 캡슐과 유리.
private struct ConfirmButtonStyle: ViewModifier {
    enum Kind { case primary, secondary, primaryOnPhoto, secondaryOnPhoto }
    let kind: Kind

    func body(content: Content) -> some View {
        switch kind {
        case .primary:
            content.font(.headline).buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                .tint(DSColor.action).foregroundStyle(DSColor.onAction).controlSize(.large)
                .frame(minHeight: 50)
        case .secondary:
            content.font(.headline).buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                .tint(DSColor.surfaceSunken).foregroundStyle(DSColor.ink).controlSize(.large)
                .frame(minHeight: DSSpacing.tapMin)
        case .primaryOnPhoto:
            content.font(.headline).buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                .tint(.white).foregroundStyle(.black).controlSize(.large)
                .frame(minHeight: 50)
        case .secondaryOnPhoto:
            content.font(.headline).buttonStyle(.glass).buttonBorderShape(.capsule)
                .foregroundStyle(.white).controlSize(.large)
                .frame(minHeight: DSSpacing.tapMin)
        }
    }
}

/// 찍은 사진 원본 보기(`v2-CaptureOriginal`). 검은 바탕, 두 손가락 확대, 위 닫기, 아래 버튼.
private struct CapturedPhotoViewer<Actions: View>: View {
    let data: Data?
    let message: String?
    let onClose: () -> Void
    @ViewBuilder let actions: () -> Actions
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in scale = max(1, lastScale * value.magnification) }
                            .onEnded { _ in lastScale = scale }
                    )
                    .onTapGesture(count: 2) {
                        scale = 1
                        lastScale = 1
                    }
                    .accessibilityLabel("찍은 사진")
            }
        }
        .safeAreaInset(edge: .top) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.body.weight(.semibold))
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .accessibilityLabel("원본 닫기")
                Spacer()
            }
            .padding(.horizontal, DSSpacing.s4)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: DSSpacing.s2) {
                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.white)
                }
                actions()
            }
            .padding(.horizontal, DSSpacing.s4)
            .padding(.bottom, DSSpacing.s2)
        }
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
