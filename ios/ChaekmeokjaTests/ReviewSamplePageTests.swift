import APIClient
import Testing

@testable import Chaekmeokja

/// 예시 책 되짚어 보기의 사진 카드는 쪽수 넣기 대신 시 제목을 보인다.
@MainActor
@Suite
struct ReviewSamplePageTests {
    private func makeModel(isSample: Bool) -> ReviewModel {
        ReviewModel(
            sessionId: "ss_sample",
            reviewAPI: NoReviewAPI(),
            photosAPI: NoPhotosAPI(),
            imageLoader: PhotoImageLoader(
                photosAPI: NoPhotosAPI(), fetcher: EphemeralImageFetcher(), now: { MySentencesFixtures.now }),
            uploadQueue: nil,
            onClose: {},
            isSample: isSample
        )
    }

    @Test("예시 책 세션 → 사진 카드 쪽수 자리에 \"서시\"")
    func samplePageIsPoemTitle() {
        #expect(makeModel(isSample: true).pageText(photoId: "ph_sample") == "서시")
    }

    @Test("내 책 세션에서 쪽수가 없으면 → \"쪽수 넣기\" 자리 문구(대조군)")
    func ownBookAsksPage() {
        let text = makeModel(isSample: false).pageText(photoId: "ph_sample")
        #expect(text != "서시")
        #expect(text == String(localized: .reviewAddPage))
    }
}
