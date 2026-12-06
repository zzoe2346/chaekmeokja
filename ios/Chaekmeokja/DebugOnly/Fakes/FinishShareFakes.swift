import APIClient
import Foundation
import SwiftUI
import UIKit

// 결산 공유를 개발 도구와 카탈로그(`-screen summary -state share` 등)가 여는 가짜.
// 이번 독서 한 번의 결산이다. 표지 그림은 앱이 그린 가짜 그림이다. 실제 사용자 사진은 쓰지 않는다.

/// 개발 도구에서 고르는 가짜 결산 조건.
struct FinishShareFakeOptions: Equatable {
    enum Sentences: String, CaseIterable, Identifiable {
        case none
        case one
        case many

        var id: String { rawValue }
    }

    enum ReadLength: String, CaseIterable, Identifiable {
        /// 3분.
        case short
        /// 58분.
        case standard
        /// 2시간 10분.
        case long

        var id: String { rawValue }

        var seconds: Int {
            switch self {
            case .short: 180
            case .standard: 3_480
            case .long: 7_800
            }
        }
    }

    var hasCover = true
    var sentences: Sentences = .many
    var hasActions = true
    var readLength: ReadLength = .standard
}

enum FinishShareFixtures {
    /// 가짜 책 제목과 저자.
    static let bookTitle = "느리게 읽는 사람의 시간"
    static let author = "한서윤"
    /// 가짜 표지 그림 자리. 받지 않는다(그림은 `coverImage()`가 그린다).
    static let coverURL = URL(string: "https://example.invalid/finish-share-cover.png")

    /// 이번 독서를 시작한 때. 한국 시간 12월 7일 저녁.
    static let startedAt = ISO8601DateFormatter().date(from: "2026-12-07T11:20:00Z") ?? Date()

    /// 책 상세. 제목, 저자, 색 표지만 쓴다.
    static func book(id: String = "bk_1") -> BookDetail {
        BookDetail(
            id: id, title: bookTitle, author: author, status: .reading, highlightCount: 27, actionCount: 4,
            sessionTotal: 0, sessions: [])
    }

    /// 방금 남긴 문장과 울림. 결산 장(`SummaryWrapScreenFixtures`)과 같은 문장.
    static let sentences: [FinishShareData.Sentence] = [
        .init(text: "질문은 답보다 오래 남는다", rating: 3),
        .init(text: "천천히 읽은 문장만 내 것이 된다", rating: 5),
        .init(text: "작은 습관이 내일의 나를 만든다", rating: nil),
        .init(text: "기록하지 않은 생각은 금방 흩어진다", rating: 4),
        .init(text: "좋은 책은 읽는 사람을 조금씩 바꾼다", rating: 5),
    ]

    /// 긴 문장(판에 맞게 줄어드는지 보는 것).
    static let longSentence = FinishShareData.Sentence(
        text:
            "책을 천천히 읽는다는 것은 단지 속도를 늦추는 일이 아니라, 문장 하나가 내 안에 머무를 시간을 내어 주는 일이고, 그렇게 머문 문장만이 오래도록 나를 바꾼다",
        rating: 2)

    /// 해보기 둘.
    static let actions = [
        SessionSummaryAction(id: "act_share_1", content: "회의에서 질문 하나 먼저 하기"),
        SessionSummaryAction(id: "act_share_2", content: "자기 전 10분 천천히 읽기"),
    ]

    /// 이번 독서 요약. 58분, 사진 4장, 문장 5개, 해보기 둘.
    static var summary: SessionSummary {
        SessionSummary(
            readSeconds: 3_480, photoCount: 4, savedCount: sentences.count, actions: actions,
            askNotification: false)
    }

    /// 기본 조건(표지 그림 없음 = 색 표지, 문장 5개, 해보기 둘, 58분)의 결산 값. 결산 화면과 같은 셈으로 만든다.
    static var data: FinishShareData {
        FinishShareData.make(
            sessionDate: startedAt, summary: summary, book: book(), bookId: "bk_1", fallbackTitle: nil,
            sentences: sentences)
    }

    /// 개발 도구에서 고른 조건의 결산 값.
    static func data(_ options: FinishShareFakeOptions) -> FinishShareData {
        let picked: [FinishShareData.Sentence] =
            switch options.sentences {
            case .none: []
            case .one: [sentences[1]]
            case .many: sentences + [longSentence]
            }
        let summary = SessionSummary(
            readSeconds: options.readLength.seconds, photoCount: 4, savedCount: picked.count,
            actions: options.hasActions ? actions : [], askNotification: false)
        var detail = book()
        if options.hasCover { detail.coverUrl = coverURL }
        return FinishShareData.make(
            sessionDate: startedAt, summary: summary, book: detail, bookId: detail.id, fallbackTitle: nil,
            sentences: picked)
    }

    /// 앱이 그린 가짜 표지 그림(시안 원본의 가짜 표지: 남색 바탕, 해, 제목). 실제 사진이 아니다.
    @MainActor
    static func coverImage() -> UIImage? {
        let renderer = ImageRenderer(content: FakeCoverArt())
        renderer.scale = 2
        return renderer.uiImage
    }
}

/// 가짜 표지 그림 한 장(300×440pt).
private struct FakeCoverArt: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [Color(red: 0.153, green: 0.267, blue: 0.420), Color(red: 0.063, green: 0.122, blue: 0.212)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle()
                .fill(Color(red: 0.949, green: 0.788, blue: 0.298))
                .frame(width: 78, height: 78)
                .offset(x: 174, y: 62)
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: FinishShareFixtures.bookTitle)
                    .font(.system(size: 36, weight: .semibold, design: .serif))
                Text(verbatim: FinishShareFixtures.author)
                    .font(.system(size: 20))
                    .opacity(0.75)
            }
            .foregroundStyle(Color(white: 1))
            .padding(30)
            .offset(y: 220)
        }
        .frame(width: 300, height: 440)
    }
}
