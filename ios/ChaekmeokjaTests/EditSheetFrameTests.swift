import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct EditSheetFrameTests {
    @Test(
        "LIB-05 V3 책 고치기 시작 직후 → 저장 꺼짐 / 저자만 \"새 저자\" → 켜짐 / 제목을 원래 값 + 끝 공백 → 꺼짐. 대조군: 제목 공백만 → 꺼짐"
    )
    func bookEditSaveNeedsChangeFromStart() async throws {
        let harness = BookEditHarness(
            book: BookDetailFixtures.book(title: "아주 작은 습관의 힘", author: "제임스 클리어"),
            bookEditAPI: FakeBookEditAPI()
        )
        await harness.model.onAppear()
        let model = harness.model

        model.startEditing()

        // 시작 직후(처음 값 그대로)
        #expect(model.editTitle == "아주 작은 습관의 힘")
        #expect(model.editAuthor == "제임스 클리어")
        #expect(!model.canSaveEdit)

        // 저자만 바꿈
        model.editAuthor = "새 저자"
        #expect(model.canSaveEdit)

        // 저자는 처음 값으로, 제목은 원래 값 + 끝 공백
        model.editAuthor = "제임스 클리어"
        model.editTitle = "아주 작은 습관의 힘 "
        #expect(!model.canSaveEdit)

        // 대조군: 제목 공백만
        model.editTitle = "   "
        #expect(!model.canSaveEdit)

        #expect(harness.bookEditAPI.updateCalls.isEmpty)
    }

    @Test(
        "MY-05 V4 editMaxLength 5인 문장 고치기: \"가나다\" → \"3 / 5\" / \"  가나다  \" → \"3 / 5\" / 상한 nil → editCounterText nil"
    )
    func highlightEditCounterText() async throws {
        let harness = EditHarness(
            detail: HighlightDetailFixtures.detail(text: "작은 습관"),
            editAPI: EditFakeHighlightAPI(),
            editMaxLength: 5
        )
        await harness.model.onAppear()
        harness.model.startEdit()

        harness.model.editText = "가나다"
        #expect(harness.model.editCounterText == "3 / 5")

        harness.model.editText = "  가나다  "
        #expect(harness.model.editCounterText == "3 / 5")

        // 상한 nil
        let noLimit = EditHarness(
            detail: HighlightDetailFixtures.detail(text: "작은 습관"),
            editAPI: EditFakeHighlightAPI(),
            editMaxLength: nil
        )
        await noLimit.model.onAppear()
        noLimit.model.startEdit()

        noLimit.model.editText = "가나다"
        #expect(noLimit.model.editCounterText == nil)

        #expect(harness.editAPI.editCount == 0)
        #expect(noLimit.editAPI.editCount == 0)
    }
}
