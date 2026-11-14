import Foundation
import Testing

/// 동의 화면 AI 처리 "보기"가 `openAIProcessing`에 이어져 있는지 소스로 본다.
@Suite
struct AgreementAIAnchorSourceTests {
    @Test(
        "AUTH-05 V3 AgreementView.swift 소스(주석 줄 뺌): viewButton(action: model.openAIProcessing) 1번, viewButton(action: model.openPrivacy) 1번, .accessibilityLabel(\"AI 처리 보기\") 1번, AI 처리 설명 1번 / \"Anthropic\", \"Voyage\" 각 0번 / 대조군: AgreementModel.swift에 func openAIProcessing 1번, func openPrivacy 1번"
    )
    func aiViewButtonCallsOpenAIProcessing() throws {
        let view = try Self.source(at: "Chaekmeokja/Features/Agreement/AgreementView.swift")

        let once = [
            "viewButton(action: model.openAIProcessing)",
            "viewButton(action: model.openPrivacy)",
            ".accessibilityLabel(\"AI 처리 보기\")",
            "사진에서 뽑은 문장을 외부 AI 서비스로 보내 추천 문장, 연관 문장, 해보기를 만들어요",
        ]
        for text in once {
            #expect(Self.count(of: text, in: view) == 1, "\(text)")
        }

        for text in ["Anthropic", "Voyage"] {
            #expect(Self.count(of: text, in: view) == 0, "\(text)")
        }

        // 대조군: 모델에 두 함수가 따로 있다.
        let model = try Self.source(at: "Chaekmeokja/Features/Agreement/AgreementModel.swift")
        #expect(Self.count(of: "func openAIProcessing", in: model) == 1)
        #expect(Self.count(of: "func openPrivacy", in: model) == 1)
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
