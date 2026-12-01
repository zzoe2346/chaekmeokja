import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 추가 제목 아래 글자 수 카운터(SEO-231 V5). 상한은 app-config `bookTitleMaxLength`.
@Suite
@MainActor
struct BookAddCounterTests {
    private static func sheet(titleMaxLength: Int?) -> BookAddModel {
        BookAddModel(
            bookAddAPI: FakeBookAddAPI(.success(BookAddFixtures.book)),
            titleMaxLength: titleMaxLength,
            authorMaxLength: 100
        )
    }

    @Test(
        "SEO-231 V5 상한 100, 제목 \"나미야 잡화점\" → \"7 / 100\" / \"  데미안  \" → \"3 / 100\"(앞뒤 공백 뺌) / 빈 칸 → \"0 / 100\" / \"👍🏽책\" → \"2 / 100\"(글자 수). 대조군: 상한 없음 → nil"
    )
    func counterShowsTrimmedCharacterCount() {
        let sheet = Self.sheet(titleMaxLength: 100)

        #expect(sheet.titleCounterText == "0 / 100")

        sheet.title = "나미야 잡화점"
        #expect(sheet.titleCounterText == "7 / 100")

        sheet.title = "  데미안  "
        #expect(sheet.titleCounterText == "3 / 100")

        sheet.title = "👍🏽책"
        #expect(sheet.titleCounterText == "2 / 100")

        // 대조군: 상한을 모름
        let unlimited = Self.sheet(titleMaxLength: nil)
        unlimited.title = "나미야 잡화점"
        #expect(unlimited.titleCounterText == nil)
        #expect(unlimited.isTitleOverLimit == false)
    }

    @Test(
        "SEO-231 V5 상한 5, 제목 \"나미야 잡화점\" → \"7 / 5\", isTitleOverLimit true, 추가 꺼짐. 대조군: \"데미안\" → \"3 / 5\", false, 추가 켜짐"
    )
    func counterOverLimit() {
        let sheet = Self.sheet(titleMaxLength: 5)

        sheet.title = "나미야 잡화점"
        #expect(sheet.titleCounterText == "7 / 5")
        #expect(sheet.isTitleOverLimit == true)
        #expect(sheet.canAdd == false)

        // 대조군: 상한 안
        sheet.title = "데미안"
        #expect(sheet.titleCounterText == "3 / 5")
        #expect(sheet.isTitleOverLimit == false)
        #expect(sheet.canAdd == true)
    }

    @Test(
        "SEO-231 V5 서재 bookTitleMaxLength 30으로 빈 서재 독서 시작 → 책 추가 카운터 \"0 / 30\". 대조군: bookTitleMaxLength nil → nil"
    )
    func counterLimitComesFromAppConfig() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(FirstBookFixtures.noBooks)),
            bookAddAPI: FakeBookAddAPI(.success(BookAddFixtures.book)),
            bookTitleMaxLength: 30,
            directory: directory.url
        )
        await harness.model.onAppear()
        harness.model.startReading()
        let sheet = try #require(harness.model.bookAdd)

        #expect(sheet.titleCounterText == "0 / 30")

        // 대조군: 상한을 모름
        let unknownDirectory = TestDirectory()
        defer { unknownDirectory.tearDown() }
        let unknown = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(FirstBookFixtures.noBooks)),
            bookAddAPI: FakeBookAddAPI(.success(BookAddFixtures.book)),
            bookTitleMaxLength: nil,
            directory: unknownDirectory.url
        )
        await unknown.model.onAppear()
        unknown.model.startReading()
        let unknownSheet = try #require(unknown.model.bookAdd)

        #expect(unknownSheet.titleCounterText == nil)
    }
}
