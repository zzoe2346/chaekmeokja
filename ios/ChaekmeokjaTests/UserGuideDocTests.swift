import Foundation
import Testing

/// 사용자 가이드(S02)를 적은 화면 문서.
@Suite
struct UserGuideDocTests {
    @Test(
        "IOS-30 IOS-31 V14 screens.md에 \"사용자 가이드\" 1번 이상, \"17개\" 1번, S03 줄에 \"가이드\" 1번 이상. 대조군: \"온보딩은 별도 화면 없이\" 0번, S02 줄에 \"MVP 제외\" 0번"
    )
    func screensDescribeUserGuide() throws {
        let screens = try Self.document("docs/common/screens.md")
        let lines = screens.components(separatedBy: .newlines)

        #expect(Self.count(of: "사용자 가이드", in: screens) >= 1)
        #expect(Self.count(of: "17개", in: screens) == 1)

        let libraryRows = lines.filter { $0.hasPrefix("| S03 |") }
        try #require(libraryRows.count == 1, "S03 줄을 하나만 찾아야 한다: \(libraryRows.count)")
        #expect(Self.count(of: "가이드", in: libraryRows[0]) >= 1)

        // 대조군: 옛 온보딩 방침과 S02의 MVP 제외가 사라졌다.
        #expect(Self.count(of: "온보딩은 별도 화면 없이", in: screens) == 0)
        let guideRows = lines.filter { $0.hasPrefix("| S02 |") }
        try #require(guideRows.count == 1, "S02 줄을 하나만 찾아야 한다: \(guideRows.count)")
        #expect(Self.count(of: "MVP 제외", in: guideRows[0]) == 0)
    }

    // MARK: - 문서 읽기

    /// 저장소 루트(`ios/`의 부모) 기준 경로의 문서.
    private static func document(_ path: String) throws -> String {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
            .deletingLastPathComponent()  // 저장소 루트
        return try String(contentsOf: repoRoot.appendingPathComponent(path), encoding: .utf8)
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
