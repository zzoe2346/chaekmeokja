import Foundation
import Testing

/// SEO-202가 더한 부품이 곡선을 직접 만들지 않고 `DSMotion`만 쓰는지 소스(주석 줄 뺌)로 본다(ADR 0039).
/// 글자 목록은 앱 테스트의 `MotionSourceTests`와 같다.
@Suite
struct SharedPartsMotionSourceTests {
    private static let forbidden = [
        "withAnimation(", ".animation(", ".smooth", ".snappy", ".easeOut", ".easeIn", ".easeInOut",
        ".spring(", ".bouncy", ".linear(",
    ]

    /// 이 이슈가 더하는 공개 타입. 이 타입을 선언한 파일을 본다.
    private static let newTypes = [
        "DSBottomBar", "DSBottomBarNote", "SentenceRow", "DSActionRow", "DSChip", "DSFlowLayout",
        "DSStepIndicator", "DSPromptSheet", "DSDisclosureRow", "DSChevron", "DSNavRow", "DSInlineError",
        "DSToastUndo", "DSToastBehavior", "DSToastTiming", "DSTextStyle",
    ]

    @Test(
        "SEO-202 V20 새 부품 타입(DSBottomBar…DSTextStyle)을 선언한 파일과 DSToast.swift(주석 줄 뺌)에 withAnimation(, .animation(, .smooth, .spring( 같은 곡선 글자 0번. 대조군: 같은 셈이 DSMotion.swift에서는 3번 이상 찾음"
    )
    func newPartsUseMotionTokensOnly() throws {
        let files = try Self.sourceFiles()
        var declaring: Set<String> = ["Components/DSToast.swift"]
        var undeclared: [String] = []
        for name in Self.newTypes {
            let found = try files.filter { file in
                try Self.codeLines(of: file).contains { Self.declares(name, in: $0.text) }
            }
            if found.isEmpty { undeclared.append(name) }
            declaring.formUnion(found)
        }
        #expect(undeclared.isEmpty, "선언한 파일을 찾지 못한 타입: \(undeclared)")
        #expect(!declaring.contains("Components/DSMotion.swift"))

        var violations: [String] = []
        for file in declaring.sorted() {
            for (number, line) in try Self.codeLines(of: file) where Self.forbidden.contains(where: line.contains) {
                violations.append("\(file):\(number) \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        #expect(violations.isEmpty, "\(violations.joined(separator: "\n"))")

        // 대조군: 같은 셈이 곡선을 정의하는 곳에서는 곡선 글자를 찾는다.
        let motion = try Self.codeLines(of: "Components/DSMotion.swift")
        #expect(motion.filter { line in Self.forbidden.contains(where: line.text.contains) }.count >= 3)
        #expect(Self.declares("DSChip", in: "public struct DSChip: View {"))
        #expect(!Self.declares("DSChip", in: "public struct DSChipRow: View {"))
    }

    // MARK: - 소스 읽기

    /// `struct 이름`이나 `enum 이름`을 단어 경계로 선언하는 줄인지.
    private static func declares(_ name: String, in line: String) -> Bool {
        let pattern = #"\b(struct|enum)\s+"# + name + #"\b"#
        return line.range(of: pattern, options: .regularExpression) != nil
    }

    private static var sourceRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // DesignSystemTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // 패키지 루트
            .appendingPathComponent("Sources/DesignSystem", isDirectory: true)
    }

    /// `Sources/DesignSystem/`에서 본 `.swift` 상대 경로, 이름순.
    private static func sourceFiles() throws -> [String] {
        let walker = try #require(FileManager.default.enumerator(atPath: sourceRoot.path))
        return walker.compactMap { $0 as? String }.filter { $0.hasSuffix(".swift") }.sorted()
    }

    /// 주석 줄을 뺀 (줄 번호, 글) 목록.
    private static func codeLines(of file: String) throws -> [(number: Int, text: String)] {
        let text = try String(contentsOf: sourceRoot.appendingPathComponent(file), encoding: .utf8)
        return text.components(separatedBy: .newlines).enumerated()
            .filter { !$0.element.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .map { (number: $0.offset + 1, text: $0.element) }
    }
}
