import DesignSystem
import SwiftUI

/// 화면 전체 불러오기 실패. 버튼은 모든 화면이 같다(SEO-171).
/// 제목은 화면이 넘긴다("<대상>을 불러오지 못했어요"). 본문은 기본 "잠시 뒤에 다시 해 주세요"이고, 연결 실패면 연결 문구를 넘긴다(SEO-230).
struct LoadFailedState: View {
    let title: String
    let message: String
    let systemImage: String
    let secondary: DSPartAction?
    let onRetry: @MainActor () -> Void

    init(
        title: String,
        message: String = ErrorText.retryLater,
        systemImage: String = "exclamationmark.triangle",
        secondary: DSPartAction? = nil,
        onRetry: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.secondary = secondary
        self.onRetry = onRetry
    }

    var errorState: DSErrorState {
        DSErrorState(
            title: title, message: message, retryTitle: ErrorText.retry,
            systemImage: systemImage, secondary: secondary, onRetry: onRetry)
    }

    var body: some View {
        errorState
    }
}
