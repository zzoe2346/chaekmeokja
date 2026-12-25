import Foundation
import Testing

/// 화면이 확인 창과 알림창을 직접 만들지 않고 `DSAlert.swift`의 부품만 쓰는지 소스(주석 줄 뺌)로 본다.
/// 직접 만들면 창이 닫히며 먼저 비는 값을 버튼이 읽어 아무 일도 하지 않는 버그가 다시 생긴다(서랍 버리기).
/// 오류 줄(`DSInlineError`)은 패키지 밖에서 만들 수 없어 컴파일이 막는다.
@Suite
struct SharedDialogSourceTests {
    private static let forbidden = [".alert(", ".confirmationDialog(", ".actionSheet(", "UIAlertController("]

    /// 직접 써도 되는 곳: (파일, 그 호출 인자에 든 글자). 글자를 입력받는 Debug 빌드의 개발용 로그인 하나.
    private static let allowed: [(path: String, token: String)] = [
        (path: "Chaekmeokja/Features/SignIn/SignInView.swift", token: "\"개발용 로그인\"")
    ]

    @Test(
        "Features·App 아래 .swift(주석 뺌)에 .alert(, .confirmationDialog( 직접 쓰기 → 개발용 로그인 빼고 0번. 대조군: 같은 셈이 DSAlert.swift에서는 둘 다 찾음"
    )
    func screensUseSharedDialogs() throws {
        let paths =
            try MovedCopy.swiftFiles(in: "Chaekmeokja/Features") + MovedCopy.swiftFiles(in: "Chaekmeokja/App")
        try #require(paths.count >= 25)
        var violations: [String] = []
        for path in paths {
            let code = try MovedCopy.code(path)
            for call in Self.forbidden {
                for arguments in InlineErrorSource.arguments(of: call, in: code)
                where !Self.allowed.contains(where: { $0.path == path && arguments.contains($0.token) }) {
                    violations.append("\(path) \(call)\(arguments.prefix(60))")
                }
            }
        }
        #expect(violations.isEmpty, "DSAlert.swift의 .dsAlert나 .dsCloseConfirm을 쓴다: \(violations)")

        // 대조군: 같은 셈이 부품 파일에서는 찾는다.
        let parts = try MovedCopy.code("Packages/DesignSystem/Sources/DesignSystem/Components/DSAlert.swift")
        #expect(InlineErrorSource.arguments(of: ".alert(", in: parts).count == 1)
        #expect(MovedCopy.count(of: "confirmationDialog(", in: parts) == 1)
    }
}
