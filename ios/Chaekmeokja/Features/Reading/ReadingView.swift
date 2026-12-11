import DesignSystem
import SwiftUI

/// 독서 중(S05, `v2-Reading`). 시안의 닫기 버튼은 두지 않는다(SES-03).
/// 독서 끝 말고 나가는 길은 오른쪽 위 더 보기 메뉴의 "이 독서 취소"다. 시스템 손짓으로는 닫지 않는다.
struct ReadingView: View {
    @State private var model: ReadingModel
    @Environment(\.scenePhase) private var scenePhase

    init(model: ReadingModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack { content }
            .interactiveDismissDisabled()
    }

    private var content: some View {
        VStack(spacing: DSSpacing.s4) {
            // 큰 글자에서 제목과 사진 수가 겹치지 않게 위아래로 둔다(H-12).
            VStack(spacing: DSSpacing.s2) {
                cover
                VStack(spacing: DSSpacing.s1) {
                    // 받기 전에도 제목과 사진 수 줄의 자리를 잡아 둔다. 받은 뒤 줄이 생겨 아래가 밀리지 않게.
                    Text(model.bookTitle ?? " ")
                        .dsTextStyle(.itemTitle)
                        .multilineTextAlignment(.center)
                    Text(model.photoCountText ?? " ")
                        .dsTextStyle(.body)
                        .foregroundStyle(DSColor.inkSecondary)
                        .accessibilityHidden(model.photoCountText == nil)
                }
            }
            .frame(maxWidth: .infinity)
            Spacer()
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                // 시계 역할. 세션을 받기 전에는 "--:--". 긴 시간("1:02:03")은 한 줄 안에서 줄인다.
                Text(model.timerText)
                    .dsTextStyle(.timer)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
            Text(.readingTipFocus)
                .dsTextStyle(.body)
                .foregroundStyle(DSColor.inkSecondary)
            if model.showsFirstPhotoTip { firstPhotoTip }
            Spacer()
        }
        .padding(DSSpacing.s4)
        // 세션을 받으면 표지, 제목, 사진 수가 흐려지며 채워진다. 첫 사진 팁도 흐려지며 나타나고 사라진다.
        .dsAnimation(value: model.session != nil)
        .dsAnimation(value: model.photoCountText)
        .dsAnimation(value: model.showsFirstPhotoTip)
        // 찍기와 독서 끝은 아래 버튼 자리(`DSBottomBar`)에 둔다. 오류 줄이 나타나고 사라질 때 막대가 움직인다.
        .dsBottomBar(animating: BarState(model)) { bottom }
        // 세션 화면 네 단계(S05, S08, S10, S11)가 같은 배경을 쓴다. 크로스페이드 때 이음새가 보이지 않게.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DSColor.bg)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu(String(localized: .readingMore), systemImage: "ellipsis") {
                    Button(String(localized: .readingCancel), systemImage: "xmark.circle", role: .destructive) {
                        Task { await model.cancelTapped() }
                    }
                }
                .disabled(model.session == nil || model.isEnding || model.isCancelling)
            }
        }
        .alert(
            String(localized: .readingCancelConfirmTitle),
            isPresented: Binding(get: { model.showsCancelConfirm }, set: { if !$0 { model.keepReading() } })
        ) {
            Button(String(localized: .readingCancelAndDelete), role: .destructive) {
                Task { await model.confirmCancel() }
            }
            Button(String(localized: .readingKeepReading), role: .cancel) { model.keepReading() }
        } message: {
            Text(model.cancelConfirmMessage)
        }
        .task { await model.onAppear() }
        .task { await model.watchUploads() }
        #if DEBUG
            .screenFailingAction(when: model.session != nil) { await model.confirmCancel() }
        #endif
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

    /// 아래 버튼 자리: 오류 문구, 찍기, 독서 끝.
    @ViewBuilder
    private var bottom: some View {
        if let message = model.message {
            Text(message)
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.inkSecondary)
        }
        // 독서 취소 실패는 알림창이 아니라 아래 막대 위 한 줄. 다음 동작(찍기, 다시 취소)이 지운다.
        if let cancelError = model.cancelErrorMessage {
            DSInlineError(cancelError, alignment: .center)
        }
        Button(action: {
            model.dismissCancelError()
            model.openCamera()
        }) {
            Label(String(localized: .readingTakePhoto), systemImage: "camera.fill")
                .padding(.horizontal, DSSpacing.s6)
        }
        // 독서 중 가장 자주 누르는 동작이라 화면의 유일한 색 입힌 유리 버튼.
        .dsGlass(prominent: true)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .disabled(model.session == nil || model.isEnding || model.isCancelling)
        Button(model.message == nil ? String(localized: .readingEndReading) : ErrorText.retry) {
            Task {
                // 들어올 때 불러오지 못했으면 다시 불러온다.
                if model.session == nil { await model.onAppear() } else { await model.endReading() }
            }
        }
        .dsGlass()
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .disabled(model.isEnding || model.isCancelling || (model.session == nil && model.message == nil))
        // 세션을 불러오지 못해도 나갈 길("독서 끝")은 남긴다. 더 보기 메뉴는 세션이 없으면 꺼진다.
        if model.session == nil, model.message != nil {
            Button(String(localized: .readingEndReading)) {
                Task { await model.endReading() }
            }
            .dsTextStyle(.body)
            .foregroundStyle(DSColor.inkSecondary)
            .disabled(model.isEnding)
        }
    }

    /// 위 책 표지(.m). 세션 `bookId`로 색을 고르고, 표지 그림이 있으면 덮는다. 세션을 받기 전에는 같은 크기의 빈 자리.
    @ViewBuilder
    private var cover: some View {
        if let paletteIndex = model.bookPaletteIndex {
            BookCover(.m, title: model.bookTitle ?? "", paletteIndex: paletteIndex, imageURL: model.bookCoverURL)
                .accessibilityHidden(true)
        } else {
            DSColor.surfaceSunken
                .frame(width: BookCover.Size.m.frame.width, height: BookCover.Size.m.frame.height)
                .clipShape(.rect(cornerRadius: DSRadius.sm))
                .accessibilityHidden(true)
        }
    }

    /// 첫 독서 팁(SES-02). 이 기기에서 사진을 한 장도 찍지 않았을 때만.
    private var firstPhotoTip: some View {
        HStack(alignment: .top, spacing: DSSpacing.s3) {
            Image(systemName: "camera")
                .fontWeight(.semibold)
                .foregroundStyle(DSColor.brand)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(.readingTipCapture)
                    .dsTextStyle(.body)
                    .fontWeight(.semibold)
                    .foregroundStyle(DSColor.ink)
                Text(.readingTipAfter)
                    .dsTextStyle(.body)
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

/// 아래 막대에 무엇이 보이는지. 바뀌면 막대가 흐려지며 다시 그린다.
private struct BarState: Equatable {
    let message: String?
    let cancelError: String?
    let hasSession: Bool

    @MainActor
    init(_ model: ReadingModel) {
        message = model.message
        cancelError = model.cancelErrorMessage
        hasSession = model.session != nil
    }
}
