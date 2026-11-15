import Foundation
import Testing

/// 두 체크 동의 화면(`v2-Agreement`)의 문구와 모양을 소스로 본다(`2026-11-16-user-agreement-two-checks`).
@Suite
struct AgreementTwoChecksSourceTests {
    @Test(
        "AUTH-04 V17 AgreementView.swift 소스(주석 줄 뺌): 안내, 모두 동의해요, 이용약관·개인정보 처리방침 줄 각 1번, \"필수\" 2번, 보기 접근성 이름 둘 각 1번, viewButton(action: model. 2번, toggleAll() 1번, DSCheckMark( 1번 / \"만 14세\", \"AI 처리\", Anthropic, Voyage, openAIProcessing, viewSlotPlaceholder 각 0번 / AgreementModel.swift에 ageConfirmed, aiAgreed, openAIProcessing 각 0번 / URLOpening.swift에 privacyAIURL 0번 / 대조군: AgreementModel.swift에 func openTerms, func openPrivacy 각 1번"
    )
    func agreementHasTwoChecks() throws {
        let view = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/Agreement/AgreementView.swift")

        let once = [
            "책먹자를 쓰려면 아래 내용에 동의해 주세요",
            "모두 동의해요",
            "이용약관에 동의해요",
            "개인정보 처리방침에 동의해요",
            ".accessibilityLabel(\"이용약관 보기\")",
            ".accessibilityLabel(\"개인정보 처리방침 보기\")",
            "toggleAll()",
            "DSCheckMark(",
        ]
        for text in once {
            #expect(Self.count(of: text, in: view) == 1, "\(text)")
        }
        #expect(Self.count(of: "필수", in: view) == 2)
        #expect(Self.count(of: "viewButton(action: model.", in: view) == 2)

        let goneFromView = [
            "만 14세",
            "AI 처리",
            "Anthropic",
            "Voyage",
            "openAIProcessing",
            "viewSlotPlaceholder",
        ]
        for text in goneFromView {
            #expect(Self.count(of: text, in: view) == 0, "\(text)")
        }

        let model = try Self.source(at: "Chaekmeokja/Features/Agreement/AgreementModel.swift")
        for text in ["ageConfirmed", "aiAgreed", "openAIProcessing"] {
            #expect(Self.count(of: text, in: model) == 0, "\(text)")
        }

        let links = try Self.source(at: "Chaekmeokja/App/URLOpening.swift")
        #expect(Self.count(of: "privacyAIURL", in: links) == 0)

        // 대조군: 같은 셈이 남은 두 "보기"를 찾는다.
        #expect(Self.count(of: "func openTerms", in: model) == 1)
        #expect(Self.count(of: "func openPrivacy", in: model) == 1)
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/` 아래 파일 하나를 그대로 읽는다.
    private static func source(at path: String) throws -> String {
        try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }

    /// `ios/` 아래 파일 하나를 읽고 주석 줄을 뺀다.
    private static func sourceWithoutComments(at path: String) throws -> String {
        try source(at: path).components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
