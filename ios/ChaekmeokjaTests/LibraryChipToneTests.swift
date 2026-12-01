import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 서재 "이어서 하기" 칩의 문구와 색(SEO-228).
@Suite
@MainActor
struct LibraryChipToneTests {
    @Test(
        "SEO-228 V7 pending review 남은 사진 3 → 칩 \"사진 3장 보기\", 1 → \"사진 1장 보기\". 대조군: 0 → \"마치기만 남음\", action 제안 3 → \"제안 3개\""
    )
    func reviewChipSaysPhotos() {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let model = Self.model(directory)

        #expect(model.chipText(for: Self.review(remaining: 3)) == "사진 3장 보기")
        #expect(model.chipText(for: Self.review(remaining: 1)) == "사진 1장 보기")

        // 대조군: 다른 칩 문구는 그대로.
        #expect(model.chipText(for: Self.review(remaining: 0)) == "마치기만 남음")
        #expect(model.chipText(for: LibraryFixtures.action) == "제안 3개")
    }

    @Test(
        "SEO-228 V6 pending review 남은 사진 0 또는 nil(마치기만 남음) → 칩 tone warn. 대조군: 남은 사진 2 → brand, action → brand"
    )
    func finishOnlyChipIsWarn() {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let model = Self.model(directory)

        #expect(model.chipTone(for: Self.review(remaining: 0)) == .warn)
        #expect(model.chipTone(for: Self.review(remaining: nil)) == .warn)

        // 대조군
        #expect(model.chipTone(for: Self.review(remaining: 2)) == .brand)
        #expect(model.chipTone(for: LibraryFixtures.action) == .brand)
    }

    // MARK: - 도우미

    private static func model(_ directory: TestDirectory) -> LibraryModel {
        LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            directory: directory.url
        ).model
    }

    private static func review(remaining: Int?) -> Library.Pending {
        Library.Pending(
            sessionId: "ses_3",
            kind: .review,
            bookTitle: "아주 작은 습관의 힘",
            endedAt: LibraryFixtures.date("2026-11-08T00:30:00Z"),
            remainingPhotoCount: remaining,
            suggestionCount: nil
        )
    }
}
