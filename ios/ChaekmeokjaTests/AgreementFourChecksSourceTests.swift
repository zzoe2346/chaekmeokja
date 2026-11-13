import Foundation
import Testing

/// 네 체크 동의 화면(`v2-Agreement`)의 문구와 모양을 소스로 본다.
@Suite
struct AgreementFourChecksSourceTests {
    @Test(
        "AUTH-05 V17 AgreementView.swift 소스: 안내·모두 동의·네 항목·AI 처리 설명 각 1번, \"필수\" 4번 / \"확인한 것으로 봐요\", \"국외 이전 포함\", Toggle(, func linkRow, 중앙점 각 0번 / .accessibilityAddTraits(.isSelected) 1번 이상 / 보기 접근성 이름 셋 각 1번 / toggleAll() 1번, model.allAgreed 1번 이상 / 대조군: SettingsView.swift에 Toggle( 1번 이상"
    )
    func agreementViewHasFourChecks() throws {
        let view = try Self.source(at: "Chaekmeokja/Features/Agreement/AgreementView.swift")

        let once = [
            "책먹자를 쓰려면 아래 내용에 동의해 주세요",
            "모두 동의해요",
            "만 14세 이상이에요",
            "이용약관에 동의해요",
            "개인정보 처리방침에 동의해요",
            "AI 처리에 동의해요",
            "사진에서 뽑은 문장을 Anthropic과 Voyage AI로 보내 추천 문장, 연관 문장, 해보기를 만들어요",
        ]
        for text in once {
            #expect(Self.count(of: text, in: view) == 1, "\(text)")
        }
        #expect(Self.count(of: "필수", in: view) == 4)

        let gone = [
            "확인한 것으로 봐요",
            "국외 이전 포함",
            "Toggle(",
            "func linkRow",
            "·",
        ]
        for text in gone {
            #expect(Self.count(of: text, in: view) == 0, "\(text)")
        }

        #expect(Self.count(of: ".accessibilityAddTraits(.isSelected)", in: view) >= 1)

        let viewLabels = [
            ".accessibilityLabel(\"이용약관 보기\")",
            ".accessibilityLabel(\"개인정보 처리방침 보기\")",
            ".accessibilityLabel(\"AI 처리 보기\")",
        ]
        for label in viewLabels {
            #expect(Self.count(of: label, in: view) == 1, "\(label)")
        }

        // 모두 동의해요 줄
        #expect(Self.count(of: "toggleAll()", in: view) == 1)
        #expect(Self.count(of: "model.allAgreed", in: view) >= 1)

        // 대조군: 같은 셈이 설정 화면의 토글을 찾는다.
        let settings = try Self.source(at: "Chaekmeokja/Features/Settings/SettingsView.swift")
        #expect(Self.count(of: "Toggle(", in: settings) >= 1)
    }

    // MARK: - 소스 읽기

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
