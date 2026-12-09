import Foundation
import Observation

/// 복습 카드로 가는 길. 푸시와 서재가 만든다.
struct ReviewCardRoute: Equatable, Sendable {
    let highlightId: String
    let reviewId: String?

    init(highlightId: String, reviewId: String?) {
        self.highlightId = highlightId
        self.reviewId = reviewId
    }

    /// 푸시 `userInfo`. `highlightId`가 `hl_` 문자열일 때만 만든다. `reviewId`는 `rv_` 문자열이면 담는다. (위험: 권한)
    init?(userInfo: [AnyHashable: Any]) {
        guard let highlightId = userInfo["highlightId"] as? String, highlightId.hasPrefix("hl_") else { return nil }
        self.highlightId = highlightId
        if let reviewId = userInfo["reviewId"] as? String, reviewId.hasPrefix("rv_") {
            self.reviewId = reviewId
        } else {
            self.reviewId = nil
        }
    }
}

/// 복습 카드(S16, 오늘의 문장) 시트 모델. 본문은 문장 상세(`HighlightDetailView`)가 그리고 받으므로,
/// 여기는 어떤 문장인지, 시트 안 스택, 닫기만 갖는다.
@MainActor
@Observable
final class ReviewCardModel: Identifiable {
    let highlightId: String
    let reviewId: String?
    /// 위 막대 제목 "오늘의 문장".
    let header = String(localized: .reviewCardHeader)
    /// 시트 안 스택. 문장 상세의 연관 있는 문장이 S13을 쌓는다.
    var path: [HighlightRoute] = []

    private let onClose: @MainActor () -> Void

    /// 같은 문장을 다시 열어도 새 카드로 보이게 인스턴스로 가린다.
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }

    init(highlightId: String, reviewId: String?, onClose: @escaping @MainActor () -> Void = {}) {
        self.highlightId = highlightId
        self.reviewId = reviewId
        self.onClose = onClose
    }

    /// 위 막대 닫기.
    func close() {
        onClose()
    }
}
