import Foundation
import Testing

/// 결산 장을 시제품대로(WRAP-PROTO): `SummaryView`가 곡선·글꼴·색을 직접 만들지 않고 새 토큰을 쓰는지 소스(주석·문자열 뺌)로 본다.
@Suite
struct WrapProtoSourceTests {
    private static let viewPath = "Chaekmeokja/Features/Summary/SummaryView.swift"
    private static let prototypePath = "Chaekmeokja/DebugOnly/FlowPrototype/FlowPrototypeView.swift"

    /// 화면에 직접 쓰면 안 되는 곡선·글꼴·색 글자.
    private static let forbidden = [
        ".font(", ".system(size:", "withAnimation(", ".animation(", ".spring(", ".easeInOut", ".snappy",
        "Color.white", "Color.black", "Color(red",
    ]

    /// 결산 장이 써야 하는 새 토큰과 진동 연결.
    private static let required = [
        "DSMotion.wrapGrow", ".dsTextStyle(.wrapHero)", "DSColor.wrapLevels", ".sentenceStyle(.wrapQuote)",
        "DSHaptic.level(", "wrapHapticEvent",
    ]

    @Test(
        "WRAP-PROTO V8 SummaryView.swift(주석·문자열 뺌) → .font(·.system(size:·withAnimation(·.spring( 같은 직접 지정 0번, DSMotion.wrapGrow·.wrapHero·DSColor.wrapLevels·.wrapQuote·DSHaptic.level(·wrapHapticEvent 1번 이상. 대조군: 같은 셈이 시제품에서 .system(size:·.spring(를 찾음"
    )
    func summaryViewUsesWrapTokens() throws {
        let view = DSSource.codeWithoutStrings(try DSSource.read(Self.viewPath))

        let direct = Self.forbidden.filter { DSSource.count(of: $0, in: view) > 0 }
        #expect(direct.isEmpty, "\(direct)")

        let missing = Self.required.filter { DSSource.count(of: $0, in: view) == 0 }
        #expect(missing.isEmpty, "\(missing)")

        // 대조군: 같은 읽기와 셈이 시제품의 직접 지정을 찾는다.
        let prototype = DSSource.codeWithoutStrings(try DSSource.read(Self.prototypePath))
        #expect(DSSource.count(of: ".system(size:", in: prototype) >= 1)
        #expect(DSSource.count(of: ".spring(", in: prototype) >= 1)
    }
}
