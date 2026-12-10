import Foundation
import Testing

/// 화면 문구를 카탈로그로 옮기며 지운 옛 소스 테스트(SEO-161) 가운데 구조 판정이 섞인 것.
/// 글자 대신 생성 심볼(`String(localized: .키)`, `Text(.키)`)을 센다. 문구 글자 자체는 SEO-161 V7이 본다.
@Suite
struct CopyMovedSourceTests {
    private static let features = "Chaekmeokja/Features/"

    @Test(
        "SEO-161 V24 (IOS-27 V17) Features 소스의 Button(role: .close) 1번 이상, 그 줄부터 3줄 안에 값이 \"닫기\"인 .accessibilityLabel(String(localized: …))가 없는 곳 0번 / BookAddView에 systemImage: \"xmark\" 버튼 0번. 대조군: CaptureView에 .accessibilityLabel(String(localized: .captureClose)) 1번 이상"
    )
    func closeButtonsHaveLabel() throws {
        let symbols = try MovedCopy.symbolValues()
        let files = try MovedCopy.swiftFiles(in: "Chaekmeokja/Features")
        try #require(!files.isEmpty, "앱 소스 파일을 찾지 못했다")
        let result = try MovedCopy.unlabeledCloseButtons(in: files, symbols: symbols)
        #expect(result.closeCount >= 1)
        #expect(result.unlabeled.isEmpty, "이름 없는 닫기 버튼: \(result.unlabeled)")

        let bookAdd = try MovedCopy.code(Self.features + "Library/BookAddView.swift")
        #expect(MovedCopy.count(of: "systemImage: \"xmark\"", in: bookAdd) == 0)

        // 대조군: 같은 셈이 촬영 화면의 닫기 이름을 찾는다.
        let capture = try MovedCopy.code(Self.features + "Capture/CaptureView.swift")
        #expect(MovedCopy.count(of: ".accessibilityLabel(String(localized: .captureClose))", in: capture) >= 1)
    }

    @Test(
        "SEO-161 V26 (SEO-156 V7) 카탈로그 모든 값과 남은 예외 목록 글자 → 습니다·십시오 없음, 중앙점 없음, 느낌표 없음, \"확인\"만인 값 없음"
    )
    func everyCopyFollowsRules() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues.count > 300, "키 \(catalog.koValues.count)개")

        var broken: [String] = []
        for key in catalog.koValues.keys.sorted() {
            for value in catalog.koValues[key] ?? [] {
                let rules = CopySupport.copyRuleViolations(value)
                if !rules.isEmpty { broken.append("\(key) \(rules): \(value)") }
            }
        }
        for entry in CopySupport.allowlist {
            let rules = CopySupport.copyRuleViolations(entry.text)
            if !rules.isEmpty { broken.append("\(entry.file) \(rules): \(entry.text)") }
        }
        #expect(broken.isEmpty, "문구 규칙 위반: \(broken)")
        // 대조군: 같은 검사가 어긴 글자를 잡는다.
        #expect(!CopySupport.copyRuleViolations("저장했습니다!").isEmpty)
    }
}
