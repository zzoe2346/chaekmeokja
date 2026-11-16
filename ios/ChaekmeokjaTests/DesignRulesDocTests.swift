import Foundation
import Testing

@Suite
struct DesignRulesDocTests {
    @Test(
        "SET-01 IOS-22 LIB-01 ACT-02 V32 design-system.md에 먹은·남긴 규칙 줄 1개, N개 더 보기와 접기 규칙, 빈 상태 틀, 출처 줄 규칙, 먹음 0번, 오늘 먹은 문장으로 해볼 만한 것 0번 / screens.md에 복습 알림 0번 / conventions.md 예시 manualTextMaxLength 1000, highlightEditMaxLength 1000"
    )
    func docsDescribeScreenRules() throws {
        let designSystem = try Self.document("docs/design/design-system.md")
        let designLines = designSystem.components(separatedBy: .newlines)

        // "먹은"과 "남긴"을 쓰는 곳은 한 줄 규칙으로 하나만 둔다.
        let eatenLeftLines = designLines.filter {
            $0.contains("먹은") && $0.contains("남긴") && $0.contains("순간")
        }
        #expect(eatenLeftLines.count == 1)

        // 펼침 규칙: 단위를 붙인 "더 보기"와 "접기".
        #expect(Self.count(of: "N개 더 보기", in: designSystem) >= 1)
        #expect(Self.count(of: "N권 더 보기", in: designSystem) >= 1)
        #expect(Self.count(of: "접기", in: designSystem) >= 1)
        #expect(Self.count(of: "접힌 글을 펴는 버튼은 \"모두 보기\"", in: designSystem) == 0)

        // 빈 상태 틀: 가운데 놓고 "서재로 가기"로 잇는다.
        let emptyStateLines = designLines.filter {
            $0.contains("빈 상태") && $0.contains("서재로 가기") && $0.contains("가운데")
        }
        #expect(emptyStateLines.count >= 1)

        // 출처 줄 규칙.
        #expect(Self.count(of: "책 제목, 132쪽", in: designSystem) >= 1)
        #expect(Self.count(of: "먹음", in: designSystem) == 0)

        // 말투 표.
        #expect(Self.count(of: "오늘 먹은 문장으로 해볼 만한 것", in: designSystem) == 0)
        #expect(Self.count(of: "이번 독서 문장으로 해볼 만한 것", in: designSystem) >= 1)
        #expect(Self.count(of: "제안을 만들지 못했어요", in: designSystem) >= 1)

        let screens = try Self.document("docs/common/screens.md")
        #expect(Self.count(of: "복습 알림", in: screens) == 0)

        let conventions = try Self.document("docs/common/conventions.md")
        #expect(Self.count(of: "\"manualTextMaxLength\": 1000", in: conventions) >= 1)
        #expect(Self.count(of: "\"highlightEditMaxLength\": 1000", in: conventions) >= 1)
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
