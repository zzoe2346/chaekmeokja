import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 서재 "이어서 하기" 칩이 남은 일을 말하는지 본다(LIB-09).
@Suite
@MainActor
struct LibraryPendingChipTests {
    @Test("LIB-09 V1 pending review remainingPhotoCount 2 → 칩 \"2장 보기\" / 1 → \"1장 보기\"")
    func reviewChipSaysPhotosToSee() {
        let harness = Self.harness()
        defer { harness.directory.tearDown() }

        #expect(harness.model.chipText(for: Self.review(remaining: 2)) == "사진 2장 보기")
        #expect(harness.model.chipText(for: Self.review(remaining: 1)) == "사진 1장 보기")
    }

    @Test("LIB-09 V2 pending review remainingPhotoCount 0 → 칩 \"마치기만 남음\". 대조군: 1 → \"1장 보기\"(0만 바뀐다)")
    func reviewChipWithNoPhotosLeftSaysFinishOnly() {
        let harness = Self.harness()
        defer { harness.directory.tearDown() }

        #expect(harness.model.chipText(for: Self.review(remaining: 0)) == "마치기만 남음")

        // 대조군
        #expect(harness.model.chipText(for: Self.review(remaining: 1)) == "사진 1장 보기")
    }

    @Test("LIB-09 V3 pending review remainingPhotoCount nil → 칩 \"마치기만 남음\"")
    func reviewChipWithoutCountSaysFinishOnly() {
        let harness = Self.harness()
        defer { harness.directory.tearDown() }

        #expect(harness.model.chipText(for: Self.review(remaining: nil)) == "마치기만 남음")
    }

    @Test("LIB-09 V4 pending action suggestionCount 3 → 칩 \"제안 3개\"")
    func actionChipUnchanged() {
        let harness = Self.harness()
        defer { harness.directory.tearDown() }

        let action = Library.Pending(
            sessionId: "ses_2",
            kind: .action,
            bookTitle: "데미안",
            endedAt: LibraryFixtures.date("2026-11-07T12:00:00Z"),
            remainingPhotoCount: nil,
            suggestionCount: 3
        )
        #expect(harness.model.chipText(for: action) == "제안 3개")
    }

    // MARK: - 도우미

    private struct Harness {
        let model: LibraryModel
        let directory: TestDirectory
    }

    private static func harness() -> Harness {
        let directory = TestDirectory()
        let library = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            directory: directory.url
        )
        return Harness(model: library.model, directory: directory)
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

    /// 저장소 루트.
    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
            .deletingLastPathComponent()  // 저장소
    }

    private static func read(_ path: String) throws -> String {
        try String(contentsOf: repoRoot.appendingPathComponent(path), encoding: .utf8)
    }

    /// 앞 공백 뒤 `//`로 시작하는 줄을 뺀다.
    private static func withoutCommentLines(_ source: String) -> String {
        source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
