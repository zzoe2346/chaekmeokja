@preconcurrency import AVFoundation
import DesignSystem
import SwiftUI

/// 촬영(S06, `v2-Capture`·`v2-CaptureBlur`·`v2-CameraDenied`·`v2-PhotoLimit`).
struct CaptureView: View {
    @Environment(AppModel.self) private var appModel
    @State private var model: CaptureModel
    @State private var camera = CameraController()
    @State private var documentQuad: DocumentQuad?
    @State private var isTorchOn = false
    /// 사진을 받는 중. 셔터를 두 번 눌러도 한 장씩(모델의 처리 중 표시 전 틈을 막음).
    @State private var isCapturing = false
    /// 화면이 떠 있다. 사라진 뒤에 설정이 끝나도 카메라를 켜지 않는다.
    @State private var isVisible = false

    /// 스캔이면 셔터 위에 넣을 곳 띠를 두고, 위 띠 가운데 제목을 넣을 곳으로 바꾼다.
    private let scan: ScanModel?

    init(model: CaptureModel, scan: ScanModel? = nil) {
        _model = State(initialValue: model)
        self.scan = scan
    }

    var body: some View {
        ZStack {
            DSColor.camera.ignoresSafeArea()
            if model.isDenied {
                denied
            } else if model.isCameraUnavailable {
                cameraUnavailable
            } else if model.isPreparingCamera {
                // 권한 확인과 카메라 켜기를 기다리는 동안에도 닫기와 꺼진 셔터를 먼저 보인다.
                VStack(spacing: 0) {
                    topBar
                    // 검은 바탕 위라 돌림표를 흰 글자색으로.
                    DSLoadingState()
                        .tint(DSColor.onCamera)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    bottomControls
                }
            } else if model.isPreviewing {
                // 카메라 앱처럼 위아래 검은 띠에 조작을 모으고, 미리 보기는 가운데에 둔다.
                // 밝은 종이 위에서도 버튼과 글자가 묻히지 않는다(HIG Materials).
                VStack(spacing: 0) {
                    topBar
                    // 확인 카드가 뜨면 미리 보기 자리에 찍은 사진을 크게 보이고, 아래 띠가 카드로 바뀐다.
                    CameraPreview(session: camera.session, quad: documentQuad)
                        .clipped()
                        .overlay {
                            if model.card == .thumbnail { capturedPhoto.transition(DSTransition.fade) }
                        }
                        .overlay(alignment: .bottom) { previewOverlay }
                    if model.card == .thumbnail {
                        confirmSheet.transition(DSTransition.rise)
                    } else {
                        bottomControls.transition(DSTransition.fade)
                    }
                }
                // 확인 카드는 아래에서 올라오고, 찍은 사진은 흐려지며 덮인다.
                .dsAnimation(value: model.card)
            }
        }
        .task {
            // 권한이 있으면 모델이 이 카메라를 설정해 보고, 실패하면 "카메라를 켤 수 없어요"를 띄운다(CAP-01).
            model.useCameraSetup(camera)
            await model.onAppear()
            // 다시 나타났을 때는 값이 그대로 true라 아래 onChange가 불리지 않는다.
            startPreview()
        }
        // "다시 해 보기"로 설정에 성공했을 때 미리 보기를 켠다.
        .onChange(of: model.isPreviewing) { startPreview() }
        .onAppear { isVisible = true }
        .onDisappear {
            isVisible = false
            camera.stop()
        }
        .fullScreenCover(
            isPresented: Binding(get: { model.showsOriginal }, set: { if !$0 { model.closeOriginal() } })
        ) { originalViewer }
        .sheet(
            isPresented: Binding(get: { model.pick != nil }, set: { if !$0 { model.pickLater() } })
        ) {
            if let pick = model.pick {
                CapturePickSheet(model: model, pick: pick)
            }
        }
        .alert(
            model.photoLimitText,
            isPresented: Binding(get: { model.showsPhotoLimit }, set: { if !$0 { model.dismissPhotoLimit() } })
        ) {
            Button(String(localized: .captureClose), role: .cancel) { model.dismissPhotoLimit() }
            if model.isScan {
                Button(String(localized: .captureStopCapturing)) { Task { await model.stopCapturingFromLimit() } }
            } else {
                Button(String(localized: .captureEndReading)) { Task { await model.endReadingFromLimit() } }
            }
        }
    }

    private var denied: some View {
        CameraNotice(
            title: String(localized: .captureCameraDenied), actionTitle: String(localized: .captureOpenSettings)
        ) {
            model.openSettings()
        } close: {
            Task { await model.close() }
        }
    }

    /// 미리 보기와 문서 찾기를 켠다. 여러 번 불러도 한 번 켠 것과 같다.
    private func startPreview() {
        guard isVisible, model.isPreviewing else { return }
        camera.setOnDocument { quad in
            let wasFound = documentQuad != nil
            documentQuad = quad
            if quad != nil, !wasFound {
                AccessibilityNotification.Announcement(String(localized: .captureDocumentFound)).post()
            }
        }
        camera.start()
    }

    /// 권한은 있는데 카메라를 설정하지 못함(CAP-01). 권한 안내와 같은 틀.
    private var cameraUnavailable: some View {
        CameraNotice(title: String(localized: .captureCameraUnavailable), actionTitle: ErrorText.retry) {
            Task { await model.retryCamera() }
        } close: {
            Task { await model.close() }
        }
    }

    /// 위 띠: 닫기, 책 제목과 사진 수, 손전등.
    private var topBar: some View {
        // 가까운 유리 버튼은 한 컨테이너로 묶어 같이 그린다(HIG Materials, Liquid Glass).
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
                    .fontWeight(.semibold)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .accessibilityLabel(String(localized: .captureClose))
            VStack(spacing: DSSpacing.s1) {
                if let title = scan.map(\.targetTitle) ?? model.bookTitle {
                    Text(title)
                        .dsTextStyle(.body)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                Text(model.headerDetail)
                    .dsTextStyle(.meta)
                    .foregroundStyle(DSColor.onCameraSecondary)
            }
            .foregroundStyle(DSColor.onCamera)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            if camera.hasTorch {
                Button {
                    isTorchOn.toggle()
                    camera.setTorch(isTorchOn)
                } label: {
                    Image(systemName: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                        .fontWeight(.semibold)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .accessibilityLabel(String(localized: .captureTorch))
                .accessibilityValue(
                    isTorchOn ? String(localized: .captureTorchOn) : String(localized: .captureTorchOff))
            } else {
                // 가운데 글자가 한쪽으로 쏠리지 않게 닫기 버튼만큼 비운다.
                Color.clear.frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
            }
        }
        // 떠 있는 유리 버튼은 큰 글자에서도 화면을 덮지 않게 상한을 둔다(서재 "독서 시작"과 같다).
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, DSSpacing.s4)
        .padding(.vertical, DSSpacing.s2)
    }

    /// 미리 보기 아래쪽: 페이지 찾음, 안내 문구, 썸네일·흐림 카드.
    private var previewOverlay: some View {
        VStack(spacing: DSSpacing.s2) {
            if let message = model.message {
                Text(message)
                    .dsTextStyle(.note)
                    .foregroundStyle(DSColor.onCamera)
            } else if model.card == nil {
                // 처음 찍을 때만: 표시한 문장만 되는 줄 알지 않게, 그냥 찍고 눌러 골라도 된다고 알린다.
                if !appModel.onboardingStore.hasSeen(.capturePick) {
                    Text(.capturePickTip)
                        .dsTextStyle(.note)
                        .foregroundStyle(DSColor.onCamera)
                        .padding(.horizontal, DSSpacing.s3)
                        .padding(.vertical, DSSpacing.s1)
                        .background(DSColor.cameraScrimLight, in: .capsule)
                        .transition(DSTransition.fade)
                }
                Text(
                    documentQuad == nil
                        ? String(localized: .captureDocumentHint) : String(localized: .captureDocumentFound)
                )
                .dsTextStyle(.sectionTitle)
                .foregroundStyle(DSColor.onCamera)
                .padding(.horizontal, DSSpacing.s3)
                .padding(.vertical, DSSpacing.s1)
                .background(DSColor.cameraScrimLight, in: .capsule)
            }
            if model.card == .blur {
                WarningCard(
                    kind: .blurry,
                    copy: WarningCard.Copy(
                        title: String(localized: .captureBlurryTitle),
                        message: String(localized: .captureBlurryMessage),
                        primaryTitle: String(localized: .captureRetake),
                        secondaryTitles: [.useAsIs: String(localized: .captureUseAsIs)]),
                    onPrimary: { model.retake() },
                    onSecondary: { _ in Task { await model.useAnyway() } }
                )
                .padding(.horizontal, DSSpacing.s4)
                .transition(DSTransition.rise)
            }
        }
        .padding(.bottom, DSSpacing.s3)
        // 안내 문구(페이지 찾음, 실패)가 바뀔 때 흐려지며 바꾼다.
        .dsAnimation(DSMotion.fade, value: model.message)
        .dsAnimation(DSMotion.fade, value: documentQuad == nil)
    }

    /// 아래 조작 한 덩어리: 스캔이면 넣을 곳 띠, 그 아래 셔터. 확인 카드와 바뀔 때 함께 흐려진다.
    private var bottomControls: some View {
        VStack(spacing: 0) {
            if let scan {
                ScanTargetStrip(model: scan)
            }
            bottomBar
        }
    }

    /// 아래 띠: 셔터.
    private var bottomBar: some View {
        Button {
            guard !isCapturing else { return }
            isCapturing = true
            Task {
                defer { isCapturing = false }
                guard let data = await camera.capture() else { return }
                // 한 장 찍었으면 첫 찍기 안내는 다 본 것이다.
                appModel.onboardingStore.markSeen(.capturePick)
                await model.shutter(data)
            }
        } label: {
            Circle()
                .fill(DSColor.onCamera)
                .frame(width: 72, height: 72)
                .overlay(Circle().stroke(DSColor.onCameraTertiary, lineWidth: 4).padding(-6))
        }
        .accessibilityLabel(String(localized: .captureShutter))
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
            DSColor.cameraScrimHeavy
            if let data = model.cardImage, let image = UIImage(data: data) {
                Button {
                    model.openOriginal()
                } label: {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: DSRadius.lg))
                        .overlay(alignment: .bottomTrailing) {
                            Label(String(localized: .captureZoomIn), systemImage: "arrow.up.left.and.arrow.down.right")
                                .dsTextStyle(.sectionTitle)
                                .foregroundStyle(DSColor.onCamera)
                                .padding(.horizontal, DSSpacing.s3)
                                .padding(.vertical, DSSpacing.s1 + 2)
                                .background(DSColor.cameraScrim, in: .capsule)
                                .padding(DSSpacing.s2)
                        }
                }
                .buttonStyle(.plain)
                .padding(DSSpacing.s4)
                .accessibilityLabel(String(localized: .captureZoomInPhoto))
            }
        }
    }

    /// 흐리지 않은 사진: 아래 띠 자리의 카드. 완료(주 버튼), 다시 찍기, 다음 쪽.
    private var confirmSheet: some View {
        // 카드의 버튼은 아래 버튼 자리(`DSBottomBar`)에 둔다. 좌우·아래 여백은 바가 정한다.
        DSBottomBar {
            VStack(spacing: DSSpacing.s4) {
                VStack(spacing: DSSpacing.s1) {
                    Text(.captureConfirmTitle)
                        .dsTextStyle(.screenTitle)
                        .fontWeight(.semibold)
                    Text(model.pendingDetail)
                        .dsTextStyle(.body)
                        .foregroundStyle(DSColor.inkSecondary)
                }
                .foregroundStyle(DSColor.ink)
                .accessibilityElement(children: .combine)
                if model.showsPickRow {
                    pickRow
                }
                confirmButtons(onPhoto: false)
            }
        }
        // 카드 위 여백: 바 위 여백(s2)에 더해 전과 같은 20pt.
        .padding(.top, DSSpacing.s3)
        .frame(maxWidth: .infinity)
        .background {
            // 홈 표시줄 아래 화면 끝까지 카드 색을 잇는다.
            UnevenRoundedRectangle(topLeadingRadius: DSRadius.xl, topTrailingRadius: DSRadius.xl)
                .fill(DSColor.surface)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    /// 확인 카드 상태 줄의 높이와 모서리. 이 줄에서만 쓰는 화면 크기 상수다.
    private static let pickRowHeight: CGFloat = 52
    private static let pickRowRadius: CGFloat = DSRadius.md

    /// 제목과 버튼 사이 "이 쪽 문장 고르기" 줄. 누르면 다음 쪽처럼 확정하고 고르기 시트를 띄운다.
    private var pickRow: some View {
        Button {
            Task { await model.pickSentences() }
        } label: {
            DSNavRow {
                Label(String(localized: .capturePickRow), systemImage: "text.badge.checkmark")
                    .dsTextStyle(.body)
                    .fontWeight(.semibold)
                    .foregroundStyle(DSColor.brand)
            }
            .padding(.horizontal, DSSpacing.s4)
            .frame(minHeight: Self.pickRowHeight)
            .background(DSColor.brandTint, in: RoundedRectangle(cornerRadius: Self.pickRowRadius))
            .contentShape(RoundedRectangle(cornerRadius: Self.pickRowRadius))
        }
        .buttonStyle(.plain)
        .dsPressable()
    }

    /// 완료를 가로로 길게, 그 아래 다시 찍기와 다음 쪽. 다시 찍기 모드는 다음 쪽이 없다.
    /// 원본 보기에서는 사진 위라 다크 환경의 주요 버튼(흰 캡슐)과 유리 버튼. 원본 보기를 닫는 일은 모델이 한다(저장 실패면 남는다).
    private func confirmButtons(onPhoto: Bool) -> some View {
        VStack(spacing: DSSpacing.s2) {
            Button {
                Task { await model.saveAndFinish() }
            } label: {
                Text(.captureDone).frame(maxWidth: .infinity)
            }
            .dsPrimary()
            HStack(spacing: DSSpacing.s2) {
                confirmSecondary(String(localized: .captureRetake), onPhoto: onPhoto) { model.retake() }
                if model.showsNextPage {
                    confirmSecondary(String(localized: .captureNextPage), onPhoto: onPhoto) {
                        Task { await model.saveAndNext() }
                    }
                }
            }
        }
    }

    /// 확인 카드의 보조 버튼. 흰 카드 위는 `surface-sunken` 캡슐, 사진 위는 유리.
    @ViewBuilder
    private func confirmSecondary(_ title: String, onPhoto: Bool, action: @escaping () -> Void) -> some View {
        let button = Button(action: action) { Text(title).frame(maxWidth: .infinity) }
        if onPhoto {
            button.dsGlass()
        } else {
            button.dsSecondary(onSurface: true)
        }
    }

    /// 확인 카드 사진의 원본. 두 손가락 확대, 닫기, 같은 버튼.
    private var originalViewer: some View {
        CapturedPhotoViewer(data: model.cardImage, message: model.message) {
            model.closeOriginal()
        } actions: {
            confirmButtons(onPhoto: true)
                .environment(\.colorScheme, .dark)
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
            DSColor.camera.ignoresSafeArea()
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
                    .accessibilityLabel(String(localized: .capturePhoto))
            }
        }
        .safeAreaInset(edge: .top) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark").fontWeight(.semibold)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .accessibilityLabel(String(localized: .captureCloseOriginal))
                Spacer()
            }
            .padding(.horizontal, DSSpacing.s4)
        }
        // 원본 보기의 버튼은 아래 버튼 자리(`DSBottomBar`)에 둔다.
        .dsBottomBar {
            if let message {
                Text(message)
                    .dsTextStyle(.note)
                    .foregroundStyle(DSColor.onCamera)
            }
            actions()
        }
        // 바탕이 늘 검정이라 닫기 유리도 다크 값으로 그린다.
        .environment(\.colorScheme, .dark)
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
