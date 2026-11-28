import DesignSystem
import SwiftUI

/// 독서 중(S05, `v2-Reading`). 시안의 닫기 버튼은 두지 않는다(SES-03).
struct ReadingView: View {
    @State private var model: ReadingModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppModel.self) private var appModel
    /// try SEO-109: 사진이 있을 때 취소 확인
    @State private var showsCancelConfirm = false
    /// 시계 글자 크기. 큰 글자 설정을 따라 커진다(H-12).
    @ScaledMetric(relativeTo: .largeTitle) private var timerSize = 64.0

    init(model: ReadingModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack { content }
    }

    /// try SEO-109: 더 보기 메뉴의 독서 취소
    private func cancelReading() {
        appModel.dismissSession()
    }

    private var content: some View {
        VStack(spacing: DSSpacing.s4) {
            // 큰 글자에서 제목과 사진 수가 겹치지 않게 위아래로 둔다(H-12).
            VStack(spacing: DSSpacing.s1) {
                Text(model.bookTitle ?? "")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                if let photos = model.photoCountText {
                    Text(photos)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
            .frame(maxWidth: .infinity)
            Spacer()
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Text(model.elapsedText ?? "")
                    .font(.system(size: timerSize, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
            Text(.readingTipFocus)
                .font(.subheadline)
                .foregroundStyle(DSColor.inkSecondary)
            if model.showsFirstPhotoTip { firstPhotoTip }
            Spacer()
            if let message = model.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            Button {
                model.openCamera()
            } label: {
                Label(String(localized: .readingTakePhoto), systemImage: "camera.fill")
                    .padding(.horizontal, DSSpacing.s6)
            }
            // 독서 중 가장 자주 누르는 동작이라 화면의 유일한 색 입힌 유리 버튼(QA4-01).
            .dsGlass(prominent: true)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .disabled(model.session == nil || model.isEnding)
            Button(model.message == nil ? String(localized: .readingEndReading) : ErrorText.retry) {
                Task {
                    // 들어올 때 불러오지 못했으면 다시 불러온다.
                    if model.session == nil { await model.onAppear() } else { await model.endReading() }
                }
            }
            .dsGlass()
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .disabled(model.isEnding || (model.session == nil && model.message == nil))
            // 세션을 불러오지 못해도 나갈 길("독서 끝")은 남긴다. 이 화면은 독서 끝 말고 나가는 길이 없다(QA1-02).
            if model.session == nil, model.message != nil {
                Button(String(localized: .readingEndReading)) {
                    Task { await model.endReading() }
                }
                .font(.subheadline)
                .foregroundStyle(DSColor.inkSecondary)
                .disabled(model.isEnding)
            }
        }
        .padding(DSSpacing.s4)
        // 세션 화면 네 단계(S05, S08, S10, S11)가 같은 배경을 쓴다. 크로스페이드 때 이음새가 보이지 않게.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DSColor.bg)
        .interactiveDismissDisabled()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("더 보기", systemImage: "ellipsis") {
                    Button("이 독서 취소", systemImage: "xmark.circle", role: .destructive) {
                        if (model.photoCount ?? 0) > 0 { showsCancelConfirm = true } else { cancelReading() }
                    }
                }
                .disabled(model.isEnding)
            }
        }
        .alert("이 독서를 취소할까요?", isPresented: $showsCancelConfirm) {
            Button("취소하고 지우기", role: .destructive) { cancelReading() }
            Button("계속 읽기", role: .cancel) {}
        } message: {
            Text("찍은 사진 \(model.photoCount ?? 0)장도 함께 지워져요")
        }
        .task { await model.onAppear() }
        .task { await model.watchUploads() }
        .fullScreenCover(
            item: Binding(get: { model.capture.map(CapturePresentation.init) }, set: { _ in })
        ) { presentation in
            CaptureView(model: presentation.model)
        }
        .alert(
            model.photoLimitText,
            isPresented: Binding(get: { model.showsPhotoLimit }, set: { if !$0 { model.dismissPhotoLimit() } })
        ) {
            Button(String(localized: .readingClose), role: .cancel) { model.dismissPhotoLimit() }
            Button(String(localized: .readingEndReading)) {
                model.dismissPhotoLimit()
                Task { await model.endReading() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.sceneBecameActive() } }
        }
    }

    /// 첫 독서 팁(SES-02). 이 기기에서 사진을 한 장도 찍지 않았을 때만.
    private var firstPhotoTip: some View {
        HStack(alignment: .top, spacing: DSSpacing.s3) {
            Image(systemName: "camera")
                .font(.body.weight(.semibold))
                .foregroundStyle(DSColor.brand)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(.readingTipCapture)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DSColor.ink)
                Text(.readingTipAfter)
                    .font(.subheadline)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DSSpacing.s4)
        .background(DSColor.brandTint, in: .rect(cornerRadius: DSRadius.lg))
        .accessibilityElement(children: .combine)
    }
}

/// 떠 있는 촬영 화면 하나.
private struct CapturePresentation: Identifiable {
    let model: CaptureModel
    var id: ObjectIdentifier { ObjectIdentifier(model) }
}
