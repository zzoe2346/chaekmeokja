import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 상세와 서재의 상태 칩이 DS `StatusChip`을 쓰는지 앱 소스로 본다.
@Suite
@MainActor
struct StatusChipSourceTests {
    private typealias Fixtures = BookDetailFixtures

    @Test(
        "IOS-24 V7 BookDetailView에 StatusChip(model.statusChipText) 1번, accentColor.opacity 0번 / LibraryView에 StatusChip(model.chipText(for: item)) 1번, .background(DSColor.brandTint, in: .capsule) 0번. 대조군: 읽는 중인 책 칩 \"읽는 중\", 다 읽은 책 \"다 읽음\""
    )
    func screensUseStatusChip() async throws {
        let detail = Self.withoutCommentLines(try Self.appSource(named: "BookDetailView.swift"))
        #expect(Self.count(of: "StatusChip(model.statusChipText)", in: detail) == 1)
        #expect(Self.count(of: "accentColor.opacity", in: detail) == 0)

        let library = Self.withoutCommentLines(try Self.appSource(named: "LibraryView.swift"))
        #expect(Self.count(of: "StatusChip(model.chipText(for: item))", in: library) == 1)
        #expect(Self.count(of: ".background(DSColor.brandTint, in: .capsule)", in: library) == 0)

        // 대조군: 칩 글자는 지금도 상태를 따른다.
        let reading = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(status: .reading)))
        )
        await reading.model.onAppear()
        #expect(reading.model.statusChipText == "읽는 중")

        let finished = BookDetailHarness(
            id: "bk_2",
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(id: "bk_2", status: .finished)))
        )
        await finished.model.onAppear()
        #expect(finished.model.statusChipText == "다 읽음")
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/Chaekmeokja/Features`에서 이름이 `name`인 파일 하나를 읽는다.
    private static func appSource(named name: String) throws -> String {
        let directory = iosRoot.appendingPathComponent("Chaekmeokja/Features", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        let matches = enumerator.compactMap { $0 as? URL }.filter { $0.lastPathComponent == name }
        try #require(matches.count == 1, "\(name)을 하나만 찾아야 한다: \(matches)")
        return try String(contentsOf: matches[0], encoding: .utf8)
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
