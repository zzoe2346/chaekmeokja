import Foundation
import Testing

/// 화면이 글꼴을 직접 지정하지 않고 디자인 시스템의 글자 역할(`DSTextStyle`)만 쓰는지 소스(주석 줄 뺌)로 본다(SEO-202).
@Suite
struct FontSourceTests {
    /// 직접 쓰면 안 되는 글자.
    static let forbidden = ".font(."

    @Test(
        "SEO-202 V17 Features/ 아래 .swift(주석 줄 뺌, pending 빼고)에 .font(. 0번. 대조군: 같은 셈이 DSTextStyle.swift에서는 .font(.를 1번 이상 찾음"
    )
    func featuresUseTextStylesOnly() throws {
        var violations: [String] = []
        for file in try Self.featureFiles() {
            for (number, line) in try Self.codeLines(at: Self.featuresRoot.appendingPathComponent(file))
            where line.contains(Self.forbidden) {
                violations.append("\(file):\(number) \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        #expect(violations.isEmpty, "\(violations.joined(separator: "\n"))")

        // 대조군: 같은 읽기로 글자 역할을 정의하는 곳에서는 글꼴 지정이 보인다.
        let textStyle = try Self.codeLines(at: Self.textStyleFile)
        #expect(textStyle.filter { $0.text.contains(Self.forbidden) }.count >= 1)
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

    private static var textStyleFile: URL {
        iosRoot.appendingPathComponent("Packages/DesignSystem/Sources/DesignSystem/Tokens/DSTextStyle.swift")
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
