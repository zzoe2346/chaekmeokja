import APIClient
import DesignSystem
import Foundation

/// 결산 공유 영상에 들어갈 값. 이번 독서(세션) 한 번의 결산이다. 결산 화면이 이미 가진 값(이번 독서 요약,
/// 방금 남긴 문장, 세션 날짜)과 "무슨 책을 읽었나"(책 제목, 저자, 표지)만 쓴다. 서버를 따로 부르지 않는다.
struct FinishShareData: Equatable, Sendable {
    /// 문장 하나와 그 울림(고르지 않았으면 nil).
    struct Sentence: Equatable, Sendable {
        let text: String
        let rating: Int?
    }

    var bookTitle: String
    var author: String?
    /// 책 검색으로 넣은 책의 표지 그림. 없으면 색 표지.
    var coverURL: URL?
    /// 색 표지의 색(`BookCoverPalette`).
    var paletteIndex: Int
    /// 이번 독서를 시작한 때(UTC). 꼬리표는 사용자 현지 날짜로 쓴다. 받지 못하면 nil("오늘의 독서").
    var date: Date?
    /// 이번 독서 시간(초).
    var readSeconds: Int
    /// 이번 독서에서 찍은 사진 수.
    var photoCount: Int
    /// 이번 독서에서 남긴 문장 수.
    var savedCount: Int
    /// 이번 독서에서 남긴 문장, 울림이 높은 순(같으면 먼저 남긴 문장 먼저). 문장 시안만 본문을 쓴다.
    var sentences: [Sentence]
    /// 이번 독서에서 꺼낸 해볼 것(해보기), 저장 순.
    var actions: [String]

    /// 결산 화면 값으로 만든다. 책 상세는 제목, 저자, 표지에만 쓰고, 받지 못하면 요약의 책 제목과 색 표지.
    static func make(
        sessionDate: Date?, summary: SessionSummary, book: BookDetail?, bookId: String?, fallbackTitle: String?,
        sentences: [Sentence]
    ) -> FinishShareData {
        let ranked = sentences.enumerated()
            .sorted { lhs, rhs in
                let left = lhs.element.rating ?? 0
                let right = rhs.element.rating ?? 0
                return left != right ? left > right : lhs.offset < rhs.offset
            }
            .map(\.element)
        let title = book?.title ?? fallbackTitle ?? ""
        return FinishShareData(
            bookTitle: title,
            author: book?.author,
            coverURL: book?.coverUrl,
            paletteIndex: BookCoverPalette.index(for: book?.id ?? bookId ?? title),
            date: sessionDate,
            readSeconds: summary.readSeconds,
            photoCount: summary.photoCount,
            savedCount: summary.savedCount,
            sentences: ranked,
            actions: summary.actions.map(\.content)
        )
    }
}
