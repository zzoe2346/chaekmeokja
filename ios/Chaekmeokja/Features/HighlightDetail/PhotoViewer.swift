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
        .accessibilityHidden(true)
    }
}

/// 원본 사진 보기. 전체 화면, 두 손가락 확대, 닫기.
struct PhotoViewer: View {
    @Bindable var model: HighlightDetailModel
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { model.closePhoto() }
                            .accessibilityLabel("닫기")
                    }
                }
                .toolbarBackground(.hidden, for: .navigationBar)
        }
        // 바탕이 늘 검정이라 닫기 유리도 다크 값으로 그린다.
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private var content: some View {
        switch model.photoState {
        case .loaded(let data):
            if let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in scale = max(1, lastScale * value.magnification) }
                            .onEnded { _ in lastScale = scale }
                    )
                    .accessibilityLabel("원본 사진")
            } else {
                failed
            }
        case .failed:
            failed
        case .idle, .loading:
            ProgressView().tint(.white)
        }
    }

    private var failed: some View {
        ContentUnavailableView {
            Label(model.photoErrorMessage ?? "사진을 불러오지 못했어요", systemImage: "photo")
        } actions: {
            Button("다시 해 보기") { Task { await model.retryPhoto() } }
                .dsPrimary()
        }
        .foregroundStyle(.white)
    }
}
