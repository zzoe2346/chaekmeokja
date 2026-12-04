import Foundation
import Testing

/// 한 장 결산(WRAP-PROTO): `SummaryView`가 곡선·글꼴·색을 직접 만들지 않고 새 토큰을 쓰는지 소스(주석·문자열 뺌)로 본다.
@Suite
struct WrapProtoSourceTests {
    private static let viewPath = "Chaekmeokja/Features/Summary/SummaryView.swift"
    private static let devToolsPath = "Chaekmeokja/DebugOnly/DevToolsView.swift"

    /// 화면에 직접 쓰면 안 되는 곡선·글꼴·색 글자.
    private static let forbidden = [
        ".font(", ".system(size:", "withAnimation(", ".animation(", ".spring(", ".easeInOut", ".snappy",
        "Color.white", "Color.black", "Color(red",
    ]

    /// 결산이 써야 하는 토큰과 진동 연결.
    private static let required = [
        "DSMotion.wrapGrow", ".dsTextStyle(.wrapHero)", "DSHaptic.level(", "wrapHapticEvent",
    ]

    @Test(
        "WRAP-PROTO V8 SummaryView.swift(주석·문자열 뺌) → .font(·.system(size:·withAnimation(·.spring( 같은 직접 지정 0번, DSMotion.wrapGrow·.wrapHero·DSHaptic.level(·wrapHapticEvent 1번 이상. 대조군: 같은 셈이 개발 도구에서 .font(를 찾음"
    )
    func summaryViewUsesWrapTokens() throws {
        let view = DSSource.codeWithoutStrings(try DSSource.read(Self.viewPath))

        let direct = Self.forbidden.filter { DSSource.count(of: $0, in: view) > 0 }
        #expect(direct.isEmpty, "\(direct)")

        let missing = Self.required.filter { DSSource.count(of: $0, in: view) == 0 }
        #expect(missing.isEmpty, "\(missing)")

        // 대조군: 같은 읽기와 셈이 개발 도구의 직접 지정을 찾는다.
        let devTools = DSSource.codeWithoutStrings(try DSSource.read(Self.devToolsPath))
        #expect(DSSource.count(of: ".font(", in: devTools) >= 1)
    }
}
