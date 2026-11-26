import Foundation
import Testing

/// 화면마다 둔 같은 값의 키를 공통 키로 합쳤는지(SEO-171). 카탈로그 ko 값으로 센다.
@Suite
struct RetryCopyCatalogTests {
    /// 공통 키로 합치며 지운 키.
    private static let removedKeys = [
        "actionDetail.retry", "actionList.retry", "actionSuggest.retry", "bookDetail.retry", "capture.retry",
        "highlight.retry", "launch.failed.retry", "library.retry", "mySentences.retry", "reading.retry",
        "review.retry", "reviewCard.retry", "settings.retry", "summary.retry", "actionDetail.retryLater",
        "bookDetail.retryLater", "highlight.failed.retryLater", "launch.failed.message",
        "library.loadFailed.message", "settings.loadFailedBody",
    ]

    @Test(
        """
        SEO-171 V4 카탈로그에서 ko 값이 다시 해 보기인 키 → error.retry 하나, \
        잠시 뒤에 다시 해 주세요인 키 → error.retryLater 하나. 대조군: 값이 닫기인 키는 2개 이상
        """
    )
    func retryCopyHasOneKeyEach() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(Self.keys(withValue: "다시 해 보기", in: catalog) == ["error.retry"])
        #expect(Self.keys(withValue: "잠시 뒤에 다시 해 주세요", in: catalog) == ["error.retryLater"])
        #expect(Self.keys(withValue: "닫기", in: catalog).count >= 2)
    }

    @Test(
        """
        SEO-171 V10 지운 화면별 키 20개 → 카탈로그에 0개. \
        대조군: error.retry, error.retryLater, launch.failed.title은 있음
        """
    )
    func screenRetryKeysAreGone() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(Self.removedKeys.count == 20)
        #expect(Self.removedKeys.filter { catalog.koValues[$0] != nil } == [])
        #expect(catalog.koValues["error.retry"] == ["다시 해 보기"])
        #expect(catalog.koValues["error.retryLater"] == ["잠시 뒤에 다시 해 주세요"])
        #expect(catalog.koValues["launch.failed.title"] == ["연결하지 못했어요"])
    }

    @Test("SEO-171 V11 되짚어 보기 불러오기 실패 제목 review.loadFailed → 되짚어 볼 문장을 불러오지 못했어요")
    func reviewLoadFailedNamesTarget() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["review.loadFailed"] == ["되짚어 볼 문장을 불러오지 못했어요"])
    }

    /// ko 값 가운데 하나가 `value`와 같은 키, 이름순.
    private static func keys(withValue value: String, in catalog: CopySupport.Catalog) -> [String] {
        catalog.koValues.filter { _, values in values.contains(value) }.keys.sorted()
    }
}
