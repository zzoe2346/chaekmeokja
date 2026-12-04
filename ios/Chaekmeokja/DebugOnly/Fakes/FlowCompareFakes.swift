import APIClient
import Foundation
import Synchronization

/// 개발 도구에서 독서 마침 흐름의 프로덕션 화면(울림 장, 인생문장 순간, 결산 장)을 여는 가짜(SEO-285).
/// 문장은 시제품(`FlowPrototypeRequest.samples`)과 같은 본문이라 나란히 비교할 수 있다.

/// `GET /highlights/{id}`와 `PUT /highlights/{id}/feeling`을 한 상태로 답하는 가짜.
///
/// - 상세는 넣은 문장만 답하고, 모르는 id는 404.
/// - 감상 저장은 세 칸으로 덮어쓰고, 세 칸이 모두 비면 지운다(서버와 같음). 저장한 뒤 상세도 바뀐다.
/// - 비슷한 문장은 없다.
final class ScreenFeelingServer: HighlightDetailAPI, HighlightFeelingAPI, Sendable {
    private let details: Mutex<[String: HighlightDetail]>

    init(_ details: [HighlightDetail]) {
        self.details = Mutex(Dictionary(details.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }))
    }

    func detail(id: String) async throws -> HighlightDetail {
        guard let detail = details.withLock({ $0[id] }) else { throw ScreenFailure.notFound }
        return detail
    }

    func similar(id: String) async throws -> [SimilarHighlight] {
        []
    }

    func saveFeeling(id: String, rating: Int?, emotions: [FeelingEmotion], memo: String) async throws
        -> HighlightDetail
    {
        try details.withLock { details in
            guard var detail = details[id] else { throw ScreenFailure.notFound }
            let isEmpty = rating == nil && emotions.isEmpty && memo.isEmpty
            detail.feeling =
                isEmpty ? nil : HighlightFeeling(rating: rating, emotions: emotions, memo: memo, updatedAt: Date())
            details[id] = detail
            return detail
        }
    }
}

/// 개발 도구에서 고르는 울림 장 문장 길이. 긴 문장에서 글자 크기와 쓰기 모드를 확인한다.
/// `UserDefaults`의 `feelingLength`에 둔다. 시뮬레이터는 `-feelingLength veryLong`처럼 실행 인자로도 넘긴다.
enum FeelingSentenceLength: String, CaseIterable, Identifiable {
    /// 세 장이 아주 김, 4줄쯤, 짧음 순서. 인생문장을 놓고 열면 첫 장(아주 김)이 보인다.
    case mixed
    case short
    case medium
    case long
    case veryLong

    static let defaultsKey = "feelingLength"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mixed: "섞어서 (아주 김 → 4줄 → 짧음)"
        case .short: "짧음 (1~2줄)"
        case .medium: "중간 (4줄쯤)"
        case .long: "김 (7줄쯤)"
        case .veryLong: "아주 김 (12줄쯤)"
        }
    }

    static var current: FeelingSentenceLength {
        UserDefaults.standard.string(forKey: defaultsKey).flatMap(Self.init(rawValue:)) ?? .short
    }

    /// 울림 장 세 문장의 본문. 짧음이면 시제품과 같은 본문.
    func texts(short: [String]) -> [String] {
        switch self {
        case .mixed: [Self.veryLongText, Self.mediumText, short[0]]
        case .short: short
        case .medium: Array(repeating: Self.mediumText, count: short.count)
        case .long: Array(repeating: Self.longText, count: short.count)
        case .veryLong: Array(repeating: Self.veryLongText, count: short.count)
        }
    }

    private static let mediumText = "하루에 한 쪽이라도 꾸준히 읽는 사람은 일 년 뒤에 전혀 다른 질문을 품고 있는 자신을 발견하게 된다"
    private static let longText =
        "우리가 책에 밑줄을 긋는 순간은 문장이 좋아서라기보다 그 문장이 오래 묵혀 둔 내 생각에 처음으로 이름을 붙여 주었기 때문이고, 그래서 밑줄은 결국 나에 대한 기록이 된다"
    private static let veryLongText =
        "어떤 책은 처음 읽을 때 아무 말도 하지 않다가 몇 해가 지나 다시 펼쳤을 때 비로소 말을 걸어오는데, 그것은 책이 바뀌어서가 아니라 그사이 내가 겪은 일들이 문장 사이의 빈자리를 채울 만큼 쌓였기 때문이며, 그래서 다시 읽기는 언제나 나를 다시 읽는 일이 된다"
}

enum FlowCompareFixtures {
    /// 시제품 예시 문장과 같은 본문과 쪽수.
    private static let samples: [(text: String, page: Int)] = [
        ("질문은 답보다 오래 남는다", 132),
        ("천천히 읽은 문장만 내 것이 된다", 147),
        ("작은 습관이 내일의 나를 만든다", 160),
        ("기록하지 않은 생각은 금방 흩어진다", 173),
        ("좋은 책은 읽는 사람을 조금씩 바꾼다", 188),
    ]

    /// 결산 장 문장의 울림, 저장 순서. 5단계가 둘, 울림 없는 문장이 하나.
    private static let wrapRatings: [Int?] = [3, 5, nil, 4, 5]

    private static let start = Date(timeIntervalSince1970: 1_796_000_000)

    private static func detail(_ index: Int, feeling: HighlightFeeling? = nil) -> HighlightDetail {
        let sample = samples[index]
        return HighlightDetail(
            id: "hl_\(index + 1)", text: sample.text, page: sample.page,
            savedAt: start.addingTimeInterval(Double(index) * 600), book: HighlightDetailFixtures.bookA,
            photoId: nil, actions: [], feeling: feeling)
    }

    /// 울림 장 세 문장(`ScreenLaunch.feelingHighlightIds`). `withFeeling`이면 첫 문장에 이미 남긴 감상(울림 4).
    static func feelingServer(_ state: ScreenState) -> ScreenFeelingServer {
        var details = (0..<3).map { detail($0) }
        let texts = FeelingSentenceLength.current.texts(short: details.map(\.text))
        for index in details.indices {
            details[index].text = texts[index]
        }
        if state == .withFeeling {
            details[0].feeling = HighlightFeeling(
                rating: 4, emotions: [.comfort, .resolve], memo: "회의 전에 다시 읽을 것", updatedAt: start)
        }
        return ScreenFeelingServer(details)
    }

    /// 결산 장 다섯 문장의 상세. 울림 3, 5, 없음, 4, 5.
    static var wrapDetails: [HighlightDetail] {
        wrapRatings.enumerated().map { index, rating in
            detail(
                index, feeling: rating.map { HighlightFeeling(rating: $0, emotions: [], memo: "", updatedAt: start) })
        }
    }

    /// 결산 장 이 책의 문장 목록 한 쪽. 서버처럼 최신순.
    static var wrapPage: HighlightPage {
        HighlightPage(
            items: wrapDetails.reversed().map {
                Highlight(id: $0.id, text: $0.text, page: $0.page, savedAt: $0.savedAt, book: $0.book)
            },
            nextCursor: nil)
    }

    /// 결산 장 요약. 문장 5개, 해보기 둘.
    static var wrapSummary: SessionSummary {
        ActionSuggestFixtures.summary(
            savedCount: wrapDetails.count,
            actions: [
                ActionSuggestFixtures.savedAction(1, content: "회의에서 질문 하나 먼저 하기"),
                ActionSuggestFixtures.savedAction(2, content: "자기 전 10분 천천히 읽기"),
            ])
    }
}
