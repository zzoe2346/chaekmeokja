import DesignSystem
import SwiftUI
import UIKit

/// 책 줄의 원본 사진 작은 그림. 받지 못했으면 회색 자리.
struct PhotoThumbnail: View {
    let state: HighlightDetailModel.PhotoState

    var body: some View {
        Group {
            if case .loaded(let data) = state, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                DSColor.surfaceSunken
            }
        }
        .frame(width: 40, height: 52)
        .clipShape(.rect(cornerRadius: DSRadius.sm))
        // 사진이 오면 표지(`BookCover`)처럼 흐려지며 바뀐다.
        .dsAnimation(value: isLoaded)
        .accessibilityHidden(true)
    }

    private var isLoaded: Bool {
        if case .loaded = state { true } else { false }
    }
}

/// 원본 사진 보기. 문장 상세의 사진 자리에서 확대 전환으로 커지는 전체 화면(`dsZoomCover`), 확대 보기(`ZoomableImage`), 닫기.
struct PhotoViewer: View {
    @Bindable var model: HighlightDetailModel
    @State private var isZoomed = false

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // 받는 중에서 사진·실패로 바뀔 때 흐려지며 바뀐다.
                .dsPhaseTransition(model.photoState)
                .background(DSColor.camera)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { model.closePhoto() }
                            .accessibilityLabel(String(localized: .highlightPhotoClose))
                    }
                }
                .toolbarBackground(.hidden, for: .navigationBar)
        }
        // 키운 사진을 끄는 손짓이 확대 전환의 끌어 닫기와 겹치지 않게, 키운 동안에는 사진만 움직인다.
        // 닫기 버튼은 키운 채로도 같은 닫기라 원래 자리로 줄어든다.
        .interactiveDismissDisabled(isZoomed)
        // 바탕이 늘 검정이라 닫기 유리도 다크 값으로 그린다.
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private var content: some View {
        switch model.photoState {
        case .loaded(let data):
            if let image = UIImage(data: data) {
                ZoomableImage(image: image, isZoomed: $isZoomed)
                    .accessibilityLabel(String(localized: .highlightPhotoAccessibilityLabel))
            } else {
                failed
            }
        case .failed:
            failed
        case .idle, .loading:
            DSLoadingState().tint(DSColor.onCamera)
        }
    }

    private var failed: some View {
        LoadFailedState(
            title: model.photoErrorMessage ?? String(localized: .highlightPhotoFailed), systemImage: "photo"
        ) {
            Task { await model.retryPhoto() }
        }
        .foregroundStyle(DSColor.onCamera)
    }
}
