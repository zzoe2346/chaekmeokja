import Foundation
import Testing

@Suite
struct CopyRulesTests {
    @Test(
        "SEO-156 V7 카탈로그 모든 값과 예외 목록 글자 → 습니다·십시오 없음, 중앙점 없음, 느낌표 없음, \"확인\"만인 값 없음"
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
        let allowlist = CopySupport.allowlistScreenCopy
        #expect(allowlist.count == 98)
        for entry in allowlist {
            let rules = CopySupport.copyRuleViolations(entry.text)
            if !rules.isEmpty { broken.append("\(entry.file) \(rules): \(entry.text)") }
        }
        #expect(broken.isEmpty, "문구 규칙 위반: \(broken)")
    }

    @Test(
        "SEO-156 V8 문구 규칙 함수 → 저장했습니다, 다시 시도하십시오, 문장·해보기, 좋아요!, 좋아요！, 확인은 위반 / 저장했어요, 확인하지 못했어요는 통과"
    )
    func ruleControls() {
        #expect(!CopySupport.copyRuleViolations("저장했습니다").isEmpty)
        #expect(!CopySupport.copyRuleViolations("다시 시도하십시오").isEmpty)
        #expect(!CopySupport.copyRuleViolations("문장·해보기").isEmpty)
        #expect(!CopySupport.copyRuleViolations("좋아요!").isEmpty)
        #expect(!CopySupport.copyRuleViolations("좋아요！").isEmpty)
        #expect(!CopySupport.copyRuleViolations("확인").isEmpty)
        #expect(!CopySupport.copyRuleViolations(" 확인 ").isEmpty)
        #expect(CopySupport.copyRuleViolations("저장했어요").isEmpty)
        #expect(CopySupport.copyRuleViolations("확인하지 못했어요").isEmpty)
    }
}
