import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 결산 공유: 이번 독서 결산 값(요약, 방금 남긴 문장, 세션 날짜, 책 제목) → 시안(S1~S6)마다 판에 보일 글과 숫자.
@MainActor
@Suite
struct FinishShareCardTests {
    private static let seoul = TimeZone(identifier: "Asia/Seoul")!

    /// 한국 시간 12월 7일 01:30에 시작한 독서(UTC로는 12월 6일).
    private static let startedAt = ISO8601DateFormatter().date(from: "2026-12-06T16:30:00Z")!

    /// 책 상세. 책 전체 문장 27개와 독서 기록이 있어도 공유에는 이번 독서 값만 쓴다.
    private static func book() -> BookDetail {
        BookDetail(
            id: "bk_share", title: "공유할 책", author: "가짜 저자", status: .finished, highlightCount: 27,
            actionCount: 9, sessionTotal: 12,
            sessions: [
                BookSession(
                    id: "se_old", startedAt: startedAt.addingTimeInterval(-86_400 * 3),
                    endedAt: startedAt.addingTimeInterval(-86_400 * 3 + 7_200), readSeconds: 7_200,
                    highlightCount: 8)
            ])
    }

    /// 이번 독서: 3480초(58분), 사진 4장, 문장 5개, 해보기 둘.
    private static func summary(readSeconds: Int = 3480, photoCount: Int = 4, savedCount: Int = 5, actions: Int = 2)
        -> SessionSummary
    {
        SessionSummary(
            readSeconds: readSeconds, photoCount: photoCount, savedCount: savedCount,
            actions: (0..<actions).map { SessionSummaryAction(id: "act_\($0)", content: "해볼 것 \($0)") },
            askNotification: false)
    }

    /// 방금 남긴 문장 5개, 저장 순서. 울림 3, 5, 없음, 4, 5.
    private static let sentences: [FinishShareData.Sentence] = [
        .init(text: "첫 문장 울림 3", rating: 3),
        .init(text: "먼저 남긴 울림 5", rating: 5),
        .init(text: "울림 없는 문장", rating: nil),
        .init(text: "울림 4 문장", rating: 4),
        .init(text: "나중에 남긴 울림 5", rating: 5),
    ]

    private static func data(
        date: Date? = startedAt, summary: SessionSummary = summary(), book: BookDetail? = book(),
        sentences: [FinishShareData.Sentence] = sentences
    ) -> FinishShareData {
        FinishShareData.make(
            sessionDate: date, summary: summary, book: book, bookId: "bk_share", fallbackTitle: "요약의 책 제목",
            sentences: sentences)
    }

    @Test(
        "FINISH-SHARE V1 이번 독서 3480초, 사진 4장, 문장 5개, 해보기 둘, 책 전체 문장 27개 → 공유 값은 이번 독서 값(3480초, 4장, 5개, 해보기 2), 문장 순서 울림 5·5·4·3·없음. 대조군: 책 상세가 없으면 요약의 책 제목"
    )
    func dataIsThisSession() {
        let data = Self.data()

        #expect(data.bookTitle == "공유할 책")
        #expect(data.author == "가짜 저자")
        #expect(data.readSeconds == 3480)
        #expect(data.photoCount == 4)
        #expect(data.savedCount == 5)
        #expect(data.actions == ["해볼 것 0", "해볼 것 1"])
        #expect(data.date == Self.startedAt)
        #expect(
            data.sentences.map(\.text) == ["먼저 남긴 울림 5", "나중에 남긴 울림 5", "울림 4 문장", "첫 문장 울림 3", "울림 없는 문장"])

        // 대조군: 책 상세를 받지 못했으면 요약의 책 제목.
        let noBook = Self.data(book: nil)
        #expect(noBook.bookTitle == "요약의 책 제목")
        #expect(noBook.author == nil)
        #expect(noBook.readSeconds == 3480)
    }

    @Test(
        "FINISH-SHARE V2 시안 여섯(서울 시간) → 꼬리표 \"12월 7일의 독서\", 숫자 칸 58분 읽은 시간·5개 남긴 문장·4장 찍은 쪽, 문장은 울림 최고 \"먼저 남긴 울림 5\"와 울림 5, 끝에 \"인생문장\", 책 전체 문장 수(27) 없음. 대조군: UTC면 \"12월 6일의 독서\", 날짜가 없으면 \"오늘의 독서\""
    )
    func everyStyleShowsThisSession() {
        for style in FinishShareStyle.allCases {
            let card = FinishShareCard(style: style, data: Self.data(), timeZone: Self.seoul)

            #expect(card.caption == "12월 7일의 독서", "\(style)")
            #expect(card.bookTitle == "공유할 책", "\(style)")
            #expect(card.author == "가짜 저자", "\(style)")
            #expect(card.stats.map(\.value) == ["58분", "5개", "4장"], "\(style)")
            #expect(card.stats.map(\.label) == ["읽은 시간", "남긴 문장", "찍은 쪽"], "\(style)")
            #expect(card.quote == "먼저 남긴 울림 5", "\(style)")
            #expect(card.focusText == "먼저 남긴 울림 5", "\(style)")
            #expect(card.rating == 5, "\(style)")
            #expect(card.hasQuote, "\(style)")
            #expect(card.brand == "인생문장", "\(style)")
            #expect(!card.allText.contains { $0.contains("27") }, "\(style)")
            #expect(!card.allText.contains("울림 4 문장"), "\(style)")
        }
        #expect(FinishShareCard(style: .s1, data: Self.data()).headline == "오늘도 한 쪽\n더 읽었어요")

        // 대조군: 날짜는 사용자 현지 날짜다. 시간대가 다르면 다른 날.
        let utc = FinishShareCard(style: .s2, data: Self.data(), timeZone: TimeZone(identifier: "UTC")!)
        #expect(utc.caption == "12월 6일의 독서")
        let noDate = FinishShareCard(style: .s2, data: Self.data(date: nil), timeZone: Self.seoul)
        #expect(noDate.caption == "오늘의 독서")
    }

    @Test(
        "FINISH-SHARE V3 문장 0개인 독서 → 문장 nil, 별 nil, 문장 자리는 S1·S5·S6 \"58분 읽음\", S2·S3·S4 책 제목, 판 글에 문장 본문 없음. 대조군: 문장이 있으면 문장 자리는 울림 최고 문장"
    )
    func fallbackWithoutSentences() {
        let empty = Self.data(summary: Self.summary(savedCount: 0), sentences: [])
        let expected: [FinishShareStyle: String] = [
            .s1: "58분 읽음", .s2: "공유할 책", .s3: "공유할 책", .s4: "공유할 책", .s5: "58분 읽음", .s6: "58분 읽음",
        ]
        for style in FinishShareStyle.allCases {
            let card = FinishShareCard(style: style, data: empty, timeZone: Self.seoul)
            #expect(card.quote == nil, "\(style)")
            #expect(card.rating == nil, "\(style)")
            #expect(!card.hasQuote, "\(style)")
            #expect(card.focusText == expected[style], "\(style)")
            #expect(card.stats.map(\.label) == ["읽은 시간", "찍은 쪽", "해볼 것"], "\(style)")
            for sentence in Self.sentences {
                #expect(!card.allText.contains(sentence.text), "\(style): \(sentence.text)")
            }

            // 대조군: 문장이 있는 독서.
            let some = FinishShareCard(style: style, data: Self.data(), timeZone: Self.seoul)
            #expect(some.focusText == "먼저 남긴 울림 5", "\(style)")
        }
    }

    @Test(
        "FINISH-SHARE V3 소개할 문장 자리 3(울림 3) → 판 문장 \"첫 문장 울림 3\", 별 3. 울림 없는 문장 → 별 nil. 범위 밖 자리 → 울림 최고 문장. 대조군: 자리 0은 울림 5"
    )
    func pickedQuote() {
        let data = Self.data()
        let third = FinishShareCard(style: .s4, data: data, quoteIndex: 3, timeZone: Self.seoul)
        #expect(third.quote == "첫 문장 울림 3")
        #expect(third.rating == 3)

        let unrated = FinishShareCard(style: .s4, data: data, quoteIndex: 4, timeZone: Self.seoul)
        #expect(unrated.quote == "울림 없는 문장")
        #expect(unrated.rating == nil)

        let outside = FinishShareCard(style: .s4, data: data, quoteIndex: 9, timeZone: Self.seoul)
        #expect(outside.quote == "먼저 남긴 울림 5")

        // 대조군
        let first = FinishShareCard(style: .s4, data: data, quoteIndex: 0, timeZone: Self.seoul)
        #expect(first.rating == 5)
    }

    @Test(
        "FINISH-SHARE V2 숫자 칸 → 0인 칸은 빼고 앞의 3개. 사진 0장, 문장 0개면 읽은 시간과 해볼 것 \"2개\". 3분 → \"3분\", 7800초 → \"2시간 10분\". 대조군: 다 있으면 해볼 것은 빠짐"
    )
    func statsSkipZeros() {
        let sparse = FinishShareCard(
            style: .s6, data: Self.data(summary: Self.summary(photoCount: 0, savedCount: 0), sentences: []),
            timeZone: Self.seoul)
        #expect(sparse.stats.map(\.label) == ["읽은 시간", "해볼 것"])
        #expect(sparse.stats.map(\.value) == ["58분", "2개"])

        let short = FinishShareCard(style: .s6, data: Self.data(summary: Self.summary(readSeconds: 180)))
        #expect(short.stats.first?.value == "3분")
        #expect(short.readTimeText == "3분 읽음")
        let long = FinishShareCard(style: .s6, data: Self.data(summary: Self.summary(readSeconds: 7_800)))
        #expect(long.stats.first?.value == "2시간 10분")

        // 대조군
        let full = FinishShareCard(style: .s6, data: Self.data())
        #expect(full.stats.count == FinishSharePolicy.maxStats)
        #expect(!full.stats.map(\.label).contains("해볼 것"))
    }

    @Test(
        "FINISH-SHARE V3 120자 문장 → 판 문장은 100자에서 잘라 \"…\"로 끝남(101자). 대조군: 100자 이하 문장은 그대로"
    )
    func longQuoteIsClipped() {
        let long = String(repeating: "가", count: 120)
        let card = FinishShareCard(
            style: .s2, data: Self.data(sentences: [.init(text: long, rating: 5)]), timeZone: Self.seoul)
        #expect(card.quote?.count == FinishSharePolicy.maxQuoteCharacters + 1)
        #expect(card.quote?.hasSuffix("\u{2026}") == true)

        let fits = String(repeating: "나", count: 100)
        let plain = FinishShareCard(
            style: .s2, data: Self.data(sentences: [.init(text: fits, rating: 5)]), timeZone: Self.seoul)
        #expect(plain.quote == fits)
    }

    @Test("FINISH-SHARE V2 시안마다 이름과 판 글 → 가운뎃점(·)이 없음, 이름 여섯은 서로 다름")
    func noMiddleDot() {
        for style in FinishShareStyle.allCases {
            let card = FinishShareCard(style: style, data: Self.data(), timeZone: Self.seoul)
            #expect(!card.allText.contains { $0.contains("·") }, "\(style)")
            #expect(!style.title.isEmpty && !style.title.contains("·"), "\(style)")
        }
        #expect(Set(FinishShareStyle.allCases.map(\.title)).count == 6)
    }
}
