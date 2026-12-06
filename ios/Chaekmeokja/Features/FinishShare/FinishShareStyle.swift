import Foundation

/// 결산 공유 영상 시안. 공유 시트에서 사용자가 고른다. 시안 원본은 HTML 6장(360×640, 되풀이 움직임)이다.
enum FinishShareStyle: String, CaseIterable, Identifiable, Sendable {
    /// 컷 셋. 표지 → 문장 → 오늘 기록, 장면 사이를 짙은 초록 띠가 쓸고 지나간다.
    case s1 = "S1"
    /// 형광펜. 종이 바탕 문장에 형광펜이 그어지고 아래 초록 띠가 올라온다.
    case s2 = "S2"
    /// 표지 속으로. 표지가 커지며 화면을 채우고 그 색 위에 문장, 끝에 작은 표지.
    case s3 = "S3"
    /// 분할 포스터. 위 표지, 아래 초록. 전환 없이 시간차로만 올라온다.
    case s4 = "S4"
    /// 카드 넘김. 표지, 문장, 기록 카드가 한 장씩 옆으로 넘어간다.
    case s5 = "S5"
    /// 초록 다듬기. 위 표지, 문장을 빠르게 쓰고 숫자가 시간차로.
    case s6 = "S6"

    var id: String { rawValue }

    /// 공유 시트가 처음 고른 시안.
    static let first: FinishShareStyle = .s1

    /// 시안 이름(공유 시트 고르기).
    var title: String {
        switch self {
        case .s1: String(localized: .finishShareStyleS1)
        case .s2: String(localized: .finishShareStyleS2)
        case .s3: String(localized: .finishShareStyleS3)
        case .s4: String(localized: .finishShareStyleS4)
        case .s5: String(localized: .finishShareStyleS5)
        case .s6: String(localized: .finishShareStyleS6)
        }
    }

    /// 문장이 없을 때 문장 자리에 쓰는 것. 앞 장면에 책 제목이 크게 나오는 시안은 읽은 시간, 나머지는 책 제목.
    var fallsBackToReadTime: Bool {
        switch self {
        case .s1, .s5, .s6: true
        case .s2, .s3, .s4: false
        }
    }
}
