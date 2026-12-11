import Foundation
import Testing

/// 화면이 돌림표(`ProgressView(`)를 직접 끼워 넣지 않고 DS 부품(`DSBusyLabel`, `DSBusyIcon`, `DSLoadingRow`,
/// `DSLoadingState`, `DSLoadingMoreRow`)만 쓰는지 소스(주석 줄 뺌)로 본다.
/// 버튼 글자 옆에 돌림표를 더하면 버튼이 넓어져 글자가 옆으로 밀린다.
@Suite
struct SpinnerSourceTests {
    /// 다른 것을 밀지 않는 자리라 직접 쓰는 곳. (Features/ 상대 경로, 그 파일에서 허용하는 수)
    static let allowed: [String: Int] = [
        // 시작 그림 아래에 겹쳐 그린다(overlay).
        "Launch/LaunchingView.swift": 1,
        // 문장을 찾는 동안 칸 전체를 차지하는 큰 돌림표. 옆에 밀릴 것이 없다.
        "Capture/CapturePickSheet.swift": 1,
        // 책 줄 오른쪽 끝. 제목이 남은 폭을 다 차지해 돌림표가 생겨도 제목은 그대로다.
        "BookPicker/BookPickerSheet.swift": 1,
        // 진행 막대(value:). 자리를 미리 잡는 막대다.
        "FinishShare/FinishShareSheet.swift": 1,
    ]

    @Test(
        "Features/ 아래 .swift(주석 줄 뺌)에 ProgressView( 0번(허용 목록 4곳 빼고). 대조군: DSStateViews.swift에 ProgressView( 1번 이상"
    )
    func featuresUseSpinnerParts() throws {
        var violations: [String] = []
        for file in try Self.featureFiles() {
            let lines = try Self.codeLines(at: Self.featuresRoot.appendingPathComponent(file))
                .filter { $0.text.contains("ProgressView(") }
            if lines.count > (Self.allowed[file] ?? 0) {
                violations += lines.map { "\(file):\($0.number) \($0.text.trimmingCharacters(in: .whitespaces))" }
            }
        }
        #expect(violations.isEmpty, "\(violations.joined(separator: "\n"))")

        // 대조군: 같은 읽기로 DS 부품 파일에서는 돌림표가 보인다.
        let parts = try Self.codeLines(at: Self.stateViewsFile)
        #expect(parts.filter { $0.text.contains("ProgressView(") }.count >= 1)
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    private static var featuresRoot: URL {
        iosRoot.appendingPathComponent("Chaekmeokja/Features")
    }

    private static var stateViewsFile: URL {
        iosRoot.appendingPathComponent("Packages/DesignSystem/Sources/DesignSystem/Components/DSStateViews.swift")
    }

    /// `Features/`에서 본 상대 경로 목록.
    private static func featureFiles() throws -> [String] {
        let root = featuresRoot.standardizedFileURL.path
        guard let walker = FileManager.default.enumerator(atPath: root) else { return [] }
        return walker.compactMap { $0 as? String }.filter { $0.hasSuffix(".swift") }.sorted()
    }

    /// 주석 줄을 뺀 (줄 번호, 글) 목록.
    private static func codeLines(at url: URL) throws -> [(number: Int, text: String)] {
        let text = try String(contentsOf: url, encoding: .utf8)
        return text.components(separatedBy: .newlines).enumerated()
            .filter { !$0.element.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .map { (number: $0.offset + 1, text: $0.element) }
    }
}
