import Foundation
import Testing

/// 동의 화면 "취소"(AUTH-04, `2026-11-16-ios-qa13-start`)의 모양과 알림 문구를 소스로 본다.
@Suite
struct AgreementCancelSourceTests {
    @Test(
        "AUTH-04 V15 AgreementView.swift 소스(주석 줄 뺌): Button(\"취소\") 1번, .cancellationAction 1번, NavigationStack 1번, 알림 제목 \"올리는 중인 사진이 있어요\" 1번. 대조군: AUTH-04 V17이 세는 문구 수 그대로"
    )
    func agreementHasCancel() throws {
        let view = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/Agreement/AgreementView.swift")

        let added = [
            "Button(\"취소\")",
            ".cancellationAction",
            "NavigationStack",
            "\"올리는 중인 사진이 있어요\"",
        ]
        for text in added {
            #expect(Self.count(of: text, in: view) == 1, "\(text)")
        }

        // 대조군: AUTH-04 V17이 세는 문구 수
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

        let gone = [
            "만 14세",
            "AI 처리",
            "Anthropic",
            "Voyage",
            "openAIProcessing",
            "viewSlotPlaceholder",
        ]
        for text in gone {
            #expect(Self.count(of: text, in: view) == 0, "\(text)")
        }
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/` 아래 파일 하나를 읽고 주석 줄을 뺀다.
    private static func sourceWithoutComments(at path: String) throws -> String {
        try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
