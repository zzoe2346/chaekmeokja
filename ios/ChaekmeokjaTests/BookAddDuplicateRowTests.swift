import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 추가에서 같은 책일 때 제목 칸 아래 그 책 줄(SEO-231 V6). 줄은 표지 S(`paletteIndex`), 제목, 오류 한 줄이고
/// 누르면 책 보기. 그 아래 "이 책으로 독서 시작", 아래 주 버튼은 꺼진다.
@Suite
@MainActor
struct BookAddDuplicateRowTests {
    private static func sheet(_ error: any Error & Sendable, recorder: OpenBookRecorder) -> BookAddModel {
        BookAddModel(
            bookAddAPI: FakeThrowingBookAddAPI(error),
            titleMaxLength: 100,
            authorMaxLength: 100,
            onOpenBook: { id in recorder.record(id) }
        )
    }

    @Test(
        "SEO-231 V6 제목 \"  데미안  \", 409 details.bookId \"bk_1\" → duplicateBook(bk_1, \"데미안\", paletteIndex 4), \"이미 서재에 있는 책이에요\", 추가 꺼짐, 줄 누름 → onOpenBook(\"bk_1\"). 대조군: bookId 없는 409 → nil, 같은 문구"
    )
    func duplicateRowCarriesTheBook() async throws {
        let recorder = OpenBookRecorder()
        let sheet = Self.sheet(BookAddDuplicateFixtures.withBookId, recorder: recorder)
        #expect(sheet.duplicateBook == nil)

        sheet.title = "  데미안  "
        await sheet.add()

        let duplicate = try #require(sheet.duplicateBook)
        #expect(duplicate.bookId == "bk_1")
        #expect(duplicate.title == "데미안")
        #expect(duplicate.paletteIndex == 4)
        #expect(sheet.message == "이미 서재에 있는 책이에요")
        #expect(sheet.canAdd == false)
        #expect(sheet.showsStartDuplicate == true)

        sheet.openDuplicate()
        #expect(recorder.openedIds == ["bk_1"])

        // 대조군: details에 bookId가 없는 409
        let plainRecorder = OpenBookRecorder()
        let plain = Self.sheet(BookAddDuplicateFixtures.withoutBookId, recorder: plainRecorder)
        plain.title = "데미안"
        await plain.add()

        #expect(plain.duplicateBook == nil)
        #expect(plain.message == "이미 서재에 있는 책이에요")
        #expect(plain.showsStartDuplicate == false)
        plain.openDuplicate()
        #expect(plainRecorder.openedIds.isEmpty)
    }

    @Test(
        "SEO-231 V6 같은 책 줄이 보인 뒤 제목을 고침 → duplicateBook nil, 추가 켜짐 / 다시 409 뒤 저자를 고침 → nil. 대조군: 고치기 전에는 줄이 남고 추가 꺼짐"
    )
    func editingClearsDuplicateRow() async throws {
        let recorder = OpenBookRecorder()
        let sheet = Self.sheet(BookAddDuplicateFixtures.withBookId, recorder: recorder)
        sheet.title = "데미안"
        await sheet.add()

        // 대조군: 고치기 전
        #expect(sheet.duplicateBook?.bookId == "bk_1")
        #expect(sheet.canAdd == false)

        sheet.title = "데미안 2"

        #expect(sheet.duplicateBook == nil)
        #expect(sheet.canAdd == true)

        await sheet.add()
        #expect(sheet.duplicateBook?.title == "데미안 2")

        sheet.author = "헤르만 헤세"

        #expect(sheet.duplicateBook == nil)
        #expect(sheet.canAdd == true)
    }
}
