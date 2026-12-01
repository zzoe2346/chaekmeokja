import Foundation
import Testing

@testable import Chaekmeokja

/// 개발 도구 버튼을 띄울지(SEO-250). `-screen`으로 연 가짜 화면과 테스트 실행에서는 띄우지 않는다.
@Suite
struct DevOverlayTests {
    struct Row: Sendable, CustomTestStringConvertible {
        let arguments: [String]
        let environment: [String: String]
        let expected: Bool

        var testDescription: String { "\(arguments) \(environment.keys.sorted()) → \(expected)" }
    }

    static let rows: [Row] = [
        Row(arguments: ["/app/Chaekmeokja"], environment: [:], expected: true),
        Row(arguments: ["/app/Chaekmeokja"], environment: ["HOME": "/Users/dev"], expected: true),
        Row(arguments: ["/app/Chaekmeokja", "-screen", "library"], environment: [:], expected: false),
        Row(
            arguments: ["/app/Chaekmeokja", "-screen", "review", "-state", "lowOcr"], environment: [:], expected: false),
        Row(arguments: ["/app/Chaekmeokja", "-screen", "catalog"], environment: [:], expected: false),
        Row(
            arguments: ["/app/Chaekmeokja"],
            environment: ["XCTestConfigurationFilePath": "/tmp/fake-config.xctestconfiguration"],
            expected: false),
    ]

    @Test(
        """
        SEO-250 V7 실행 인자 없음 → 버튼 띄움 / -screen library, -screen review -state lowOcr, -screen catalog → 안 띄움 \
        / 환경에 XCTestConfigurationFilePath → 안 띄움
        """,
        arguments: rows
    )
    func shouldInstall(row: Row) {
        #expect(DevOverlay.shouldInstall(arguments: row.arguments, environment: row.environment) == row.expected)
    }

    @Test("SEO-250 V7 지금 이 테스트 실행의 실행 인자와 환경 → 버튼 띄우지 않음")
    func currentTestRunDoesNotInstall() {
        let process = ProcessInfo.processInfo
        #expect(DevOverlay.shouldInstall(arguments: process.arguments, environment: process.environment) == false)
    }
}
