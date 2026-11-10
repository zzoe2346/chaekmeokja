@preconcurrency import AVFoundation
import DesignSystem
import SwiftUI

/// 촬영(S06, `v2-Capture`·`v2-CaptureBlur`·`v2-CameraDenied`·`v2-PhotoLimit`).
struct CaptureView: View {
    @State private var model: CaptureModel
    @State private var camera = CameraController()
    @State private var documentFound = false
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
                CameraPreview(session: camera.session)
                    .ignoresSafeArea()
                    .overlay {
                        if documentFound {
                            RoundedRectangle(cornerRadius: DSRadius.md)
                                .stroke(DSColor.brand, lineWidth: 3)
                                .padding(DSSpacing.s6)
                        }
                    }
                controls
            }
        }
        .task {
            await model.onAppear()
            if model.isPreviewing {
                camera.setOnDocumentFound { found in documentFound = found }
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

    private var controls: some View {
        VStack {
            HStack {
                Button {
                    Task { await model.close() }
                } label: {
                    Image(systemName: "xmark")
                        .frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
                }
                .accessibilityLabel("닫기")
                .dsGlass()
                Spacer()
                if documentFound {
                    Text("페이지를 찾았어요")
                        .font(.footnote)
                        .padding(.horizontal, DSSpacing.s3)
                        .padding(.vertical, DSSpacing.s2)
                        .dsGlass()
                }
                Spacer()
            }
            .padding(DSSpacing.s4)
            Spacer()
            if let message = model.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.white)
            }
            if let card = model.card {
                cardView(card)
            }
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
            .disabled(!model.isShutterEnabled || isCapturing)
            .opacity(model.isShutterEnabled && !isCapturing ? 1 : 0.4)
            .padding(.bottom, DSSpacing.s6)
        }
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

/// AVCaptureVideoPreviewLayer를 SwiftUI에.
private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
