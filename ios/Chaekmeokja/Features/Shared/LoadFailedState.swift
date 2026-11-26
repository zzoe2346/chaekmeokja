import DesignSystem
import SwiftUI

/// 화면 전체 불러오기 실패. 본문과 버튼은 모든 화면이 같다(SEO-171).
/// 제목만 화면이 넘긴다("<대상>을 불러오지 못했어요").
struct LoadFailedState: View {
    let title: String
    let systemImage: String
    let secondary: DSPartAction?
    let onRetry: @MainActor () -> Void

    init(
        title: String,
        systemImage: String = "exclamationmark.triangle",
        secondary: DSPartAction? = nil,
        onRetry: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.secondary = secondary
        self.onRetry = onRetry
    }

    var errorState: DSErrorState {
        DSErrorState(
            title: title, message: ErrorText.retryLater, retryTitle: ErrorText.retry,
            systemImage: systemImage, secondary: secondary, onRetry: onRetry)
    }

    var body: some View {
        errorState
    }
}
