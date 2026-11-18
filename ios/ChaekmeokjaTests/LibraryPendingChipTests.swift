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

        #expect(harness.model.chipText(for: Self.review(remaining: 2)) == "2장 보기")
        #expect(harness.model.chipText(for: Self.review(remaining: 1)) == "1장 보기")
    }

    @Test("LIB-09 V2 pending review remainingPhotoCount 0 → 칩 \"마치기만 남음\". 대조군: 1 → \"1장 보기\"(0만 바뀐다)")
    func reviewChipWithNoPhotosLeftSaysFinishOnly() {
        let harness = Self.harness()
        defer { harness.directory.tearDown() }

        #expect(harness.model.chipText(for: Self.review(remaining: 0)) == "마치기만 남음")

        // 대조군
        #expect(harness.model.chipText(for: Self.review(remaining: 1)) == "1장 보기")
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

    @Test(
        "LIB-09 V5 LibraryModel.swift, ComponentGallery.swift, design-system.md, LibraryModelTests.swift에 \"장 남음\" 0번. ComponentGallery.swift·design-system.md에 \"1장 보기\" 각 1번 이상, LibraryModel.swift에 \"장 보기\"와 \"마치기만 남음\" 각 1번"
    )
    func oldChipCopyIsGone() throws {
        let model = try Self.read("ios/Chaekmeokja/Features/Library/LibraryModel.swift")
        let gallery = try Self.read("ios/Packages/DesignSystem/Sources/DesignSystem/Gallery/ComponentGallery.swift")
        let designSystem = try Self.read("docs/design/design-system.md")
        let modelTests = try Self.read("ios/ChaekmeokjaTests/LibraryModelTests.swift")

        #expect(Self.count(of: "장 남음", in: model) == 0)
        #expect(Self.count(of: "장 남음", in: gallery) == 0)
        #expect(Self.count(of: "장 남음", in: designSystem) == 0)
        #expect(Self.count(of: "장 남음", in: modelTests) == 0)

        #expect(Self.count(of: "1장 보기", in: gallery) >= 1)
        #expect(Self.count(of: "1장 보기", in: designSystem) >= 1)

        let modelCode = Self.withoutCommentLines(model)
        #expect(Self.count(of: "장 보기", in: modelCode) == 1)
        #expect(Self.count(of: "마치기만 남음", in: modelCode) == 1)
    }

    @Test(
        "LIB-09 V6 screens.md 시안 표에 \"이어서 하기 칩 문구\"와 \"LIB-09\"가 든 줄이 1개이고, S03 v2-Main 줄 바로 아래에 있다"
    )
    func screensListsChipBoardBelowMain() throws {
        let lines = try Self.read("docs/common/screens.md").components(separatedBy: .newlines)

        let chipRows = lines.indices.filter {
            lines[$0].contains("이어서 하기 칩 문구") && lines[$0].contains("LIB-09")
        }
        #expect(chipRows.count == 1)

        let row = try #require(chipRows.first)
        try #require(row > 0)
        let above = lines[row - 1]
        #expect(above.hasPrefix("| S03"))
        #expect(above.contains("`v2-Main`"))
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
