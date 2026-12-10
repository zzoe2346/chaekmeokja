import Foundation
import Testing

@testable import Chaekmeokja

/// 사용자 가이드 시트의 카드, 넘김, 주 버튼 이름, 그림 진행값, ? 버튼으로 여는 서재 모델.
@Suite
@MainActor
struct GuideSheetTests {
    @Test(
        "IOS-30 V5 openGuide() → isGuidePresented true, guideOpensFirstTime false / openGuide()를 두 번 연달아 → 여전히 true, guideHintCount 0"
    )
    func questionButtonOpensGuide() {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.empty())),
            directory: directory.url
        )
        let model = harness.model

        model.openGuide()

        #expect(model.isGuidePresented == true)
        #expect(model.guideOpensFirstTime == false)

        // 두 번 연달아 열어도 열린 채이고 힌트는 늘지 않는다.
        model.openGuide()
        model.openGuide()

        #expect(model.isGuidePresented == true)
        #expect(model.guideOpensFirstTime == false)
        #expect(model.guideHintCount == 0)
    }

    @Test(
        "IOS-30 V7 GuidePage.all → 4개, 제목 \"읽다가 좋은 문장을 만나면\", \"그 쪽을 찍어 두세요\", \"남길 문장을 골라요\", \"오늘의 문장\", 본문은 Design 표의 글자와 줄 나눔 그대로. 네 본문 모두 .로 끝나지 않음"
    )
    func fourPagesWithTitlesAndBodies() {
        let pages = GuidePage.all

        #expect(pages.count == 4)
        #expect(
            pages.map(\.title) == [
                "읽다가 좋은 문장을 만나면",
                "그 쪽을 찍어 두세요",
                "남길 문장을 골라요",
                "오늘의 문장",
            ]
        )
        #expect(
            pages.map(\.body) == [
                "표시하지 않아도 괜찮아요.\n밑줄이나 형광펜이 있으면 그 문장을 알아서 골라 줘요",
                "독서가 끝나면\n찍은 쪽에서 문장을 뽑아 정리해요",
                "표시한 문장은 미리 골라져 있고,\n추천 문장도 더할 수 있어요",
                "남긴 문장이 알림으로\n다시 찾아와요",
            ]
        )
        for page in pages {
            #expect(!page.body.hasSuffix("."), "마침표로 끝나는 본문: \(page.title)")
        }
    }

    @Test(
        "IOS-30 V8 주 버튼 이름: 1~3장 \"다음\" / 4장 처음(isFirstTime true) \"시작하기\" / 4장 다시 보기(false) \"닫기\""
    )
    func primaryButtonTitles() {
        for page in 0..<3 {
            #expect(GuideSheet.buttonTitle(page: page, isFirstTime: true) == "다음")
            #expect(GuideSheet.buttonTitle(page: page, isFirstTime: false) == "다음")
        }
        #expect(GuideSheet.buttonTitle(page: 3, isFirstTime: true) == "시작하기")
        #expect(GuideSheet.buttonTitle(page: 3, isFirstTime: false) == "닫기")
    }

    @Test(
        "IOS-30 V11 넘김: 0장에서 다음 → 1장, 닫힘 0번 / 2장에서 다음 → 3장 / 3장(마지막)에서 다음 → 3장 그대로, 닫힘 1번"
    )
    func nextMovesPageOrCloses() {
        var closeCount = 0

        let fromFirst = GuideSheet.next(page: 0) { closeCount += 1 }
        #expect(fromFirst == 1)
        #expect(closeCount == 0)

        let fromThird = GuideSheet.next(page: 2) { closeCount += 1 }
        #expect(fromThird == 3)
        #expect(closeCount == 0)

        let fromLast = GuideSheet.next(page: 3) { closeCount += 1 }
        #expect(fromLast == 3)
        #expect(closeCount == 1)
    }

    @Test(
        "IOS-30 V12 그림 진행값: reduceMotion true면 elapsed 0, 1.3, 2.9초 모두 0.85 / false면 elapsed 0은 0, period의 절반은 0.5(0.85와 다름)"
    )
    func illustrationProgress() {
        let period = 3.6

        for elapsed in [0, 1.3, 2.9] {
            let still = LoopingIllustration.progress(elapsed: elapsed, period: period, reduceMotion: true)
            #expect(abs(still - 0.85) < 0.000_001, "elapsed \(elapsed): \(still)")
        }

        let start = LoopingIllustration.progress(elapsed: 0, period: period, reduceMotion: false)
        #expect(abs(start - 0) < 0.000_001)

        let half = LoopingIllustration.progress(elapsed: period / 2, period: period, reduceMotion: false)
        #expect(abs(half - 0.5) < 0.000_001)
        #expect(abs(half - 0.85) > 0.01)
    }
}
