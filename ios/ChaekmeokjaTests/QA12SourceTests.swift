import Foundation
import Testing

/// QA12(2026-11-14 동의 화면 시뮬레이터)에서 고친 모양을 소스로 본다.
@Suite
struct QA12SourceTests {
    @Test(
        "AUTH-04 QA12-01 가장 큰 글자에서 줄을 세로로 쌓음 → AgreementView.swift에 dynamicTypeSize.isAccessibilitySize 1번 이상, VStackLayout( 1번 이상, HStackLayout( 1번 이상. 대조군: 보기 접근성 이름(이용약관, 개인정보 처리방침)은 1번씩 그대로"
    )
    func agreementStacksRowsAtAccessibilitySizes() throws {
        let view = try Self.source(at: "Chaekmeokja/Features/Agreement/AgreementView.swift")
        #expect(Self.count(of: "dynamicTypeSize.isAccessibilitySize", in: view) >= 1)
        #expect(Self.count(of: "VStackLayout(", in: view) >= 1)
        #expect(Self.count(of: "HStackLayout(", in: view) >= 1)

        // 대조군: 보기 버튼은 세로로 쌓여도 따로 남는다.
        for label in ["\"이용약관 보기\"", "\"개인정보 처리방침 보기\""] {
            #expect(Self.count(of: label, in: view) == 1, "\(label)")
        }
    }

    @Test(
        "AUTH-04 QA12-02 체크는 DS 원형 체크 → AgreementView.swift에 DSCheckMark( 1번, checkmark.circle.fill 0번, DSColor.action 0번. 대조군: ActionListView.swift에 DSCheckMark( 1번 이상"
    )
    func agreementUsesDSCheckMark() throws {
        let view = try Self.source(at: "Chaekmeokja/Features/Agreement/AgreementView.swift")
        #expect(Self.count(of: "DSCheckMark(", in: view) == 1)
        #expect(Self.count(of: "checkmark.circle.fill", in: view) == 0)
        #expect(Self.count(of: "DSColor.action", in: view) == 0)

        // 대조군: 해보기 목록도 같은 원형 체크를 쓴다.
        let actions = try Self.source(at: "Chaekmeokja/Features/Actions/ActionListView.swift")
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
