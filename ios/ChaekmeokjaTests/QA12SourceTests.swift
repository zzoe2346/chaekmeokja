import Foundation
import Testing

/// QA12(2026-11-14 동의 화면 시뮬레이터)에서 고친 모양을 소스로 본다.
@Suite
struct QA12SourceTests {
    @Test(
        "AUTH-04 QA12-02 체크는 DS 원형 체크 → AgreementView.swift에 DSCheckMark( 1번, checkmark.circle.fill 0번, DSColor.action 0번. 대조군: 해보기 줄 부품 DSActionRow.swift에 DSCheckMark( 1번 이상"
    )
    func agreementUsesDSCheckMark() throws {
        let view = try Self.source(at: "Chaekmeokja/Features/Agreement/AgreementView.swift")
        #expect(Self.count(of: "DSCheckMark(", in: view) == 1)
        #expect(Self.count(of: "checkmark.circle.fill", in: view) == 0)
        #expect(Self.count(of: "DSColor.action", in: view) == 0)

        // 대조군: 해보기 목록이 쓰는 줄 부품도 같은 원형 체크를 쓴다.
        let actions = try Self.source(at: "Packages/DesignSystem/Sources/DesignSystem/Components/DSActionRow.swift")
        #expect(Self.count(of: "DSCheckMark(", in: actions) >= 1)
    }

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/` 아래 파일 하나를 읽고 주석 줄을 뺀다.
    private static func source(at path: String) throws -> String {
        let text = try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
        return text.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
