import Foundation
import Testing

@Suite
struct CopyRulesTests {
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
