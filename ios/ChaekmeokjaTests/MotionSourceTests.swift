import Foundation
import Testing

/// 화면과 디자인 시스템 부품이 곡선과 애니메이션을 직접 만들지 않고 `DSMotion` 도구만 쓰는지 소스(주석 줄 뺌)로 본다(ADR 0039).
/// 아직 옮기지 않은 파일은 `pending`에 둔다. 옮기면 목록에서 빼고, 목록은 줄기만 한다(SOT-MOTION V4).
@Suite
struct MotionSourceTests {
    /// 직접 쓰면 안 되는 글자.
    static let forbidden = [
        "withAnimation(", ".animation(", ".smooth", ".snappy", ".easeOut", ".easeIn", ".easeInOut",
        ".spring(", ".bouncy", ".linear(",
    ]

    /// (파일, 그 줄에 들어 있는 글자). 곡선이 아닌 줄만 둔다.
    static let allowed: [(file: String, line: String)] = [
        // 가이드 그림은 시간축(`TimelineView`)으로 그린다. 곡선이 아니다.
        ("Guide/GuideSheet.swift", "TimelineView(.animation")
    ]

    /// 아직 `DSMotion`으로 옮기지 않은 화면. 탭 제목 그림은 튀는 곡선을 토큰으로 바꿀지 정한 뒤 옮긴다.
    static let pending: Set<String> = ["MainTabs/TabObjects.swift"]

    @Test(
        "SOT-MOTION V1 Features/ 아래 .swift(주석 줄 뺌, pending 빼고)에 withAnimation(, .animation(, .smooth, .snappy, .easeOut, .easeIn, .spring(, .bouncy, .linear( 0번. 대조군: DSMotion.swift에 withAnimation( 1번 이상"
    )
    func featuresUseMotionTokensOnly() throws {
        var violations: [String] = []
        for file in try Self.featureFiles() where !Self.pending.contains(file) {
            for (number, line) in try Self.codeLines(at: Self.featuresRoot.appendingPathComponent(file))
            where Self.isForbidden(line, in: file) {
                violations.append("\(file):\(number) \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        #expect(violations.isEmpty, "\(violations.joined(separator: "\n"))")

        // 대조군: 같은 읽기로 DSMotion에서는 withAnimation이 보인다.
        let motion = try Self.codeLines(at: Self.motionFile)
        #expect(motion.filter { $0.text.contains("withAnimation(") }.count >= 1)
    }

    @Test(
        "SOT-MOTION V2 Features/ 아래 .swift(주석 줄 뺌)에 accessibilityReduceMotion 0번(가이드, pending 빼고). 대조군: DSMotion.swift에 accessibilityReduceMotion 1번 이상"
    )
    func featuresLeaveReduceMotionToTokens() throws {
        // 가이드 그림은 동작 줄이기면 멈춘 그림을 그린다. `GuideSourceTests`가 고정한다.
        let exempt = Self.pending.union(["Guide/GuideSheet.swift"])
        var found: [String] = []
        for file in try Self.featureFiles() where !exempt.contains(file) {
            for (number, line) in try Self.codeLines(at: Self.featuresRoot.appendingPathComponent(file))
            where line.contains("accessibilityReduceMotion") {
                found.append("\(file):\(number)")
            }
        }
        #expect(found.isEmpty, "\(found.joined(separator: "\n"))")

        let motion = try Self.codeLines(at: Self.motionFile)
        #expect(motion.filter { $0.text.contains("accessibilityReduceMotion") }.count >= 1)
    }

    @Test(
        "SOT-MOTION V3 DesignSystem 소스(DSMotion.swift 빼고, 주석 줄 뺌)에 withAnimation(, .animation(, .smooth, .easeOut 같은 곡선 글자 0번. 대조군: 같은 셈이 DSMotion.swift에서는 곡선 글자를 3번 이상 찾음"
    )
    func designSystemUsesMotionTokensOnly() throws {
        let root = Self.iosRoot.appendingPathComponent("Packages/DesignSystem/Sources/DesignSystem")
        let motionPath = "Components/DSMotion.swift"
        let files = (FileManager.default.enumerator(atPath: root.path)?.compactMap { $0 as? String } ?? [])
            .filter { $0.hasSuffix(".swift") && $0 != motionPath }
            .sorted()
        #expect(files.count >= 10)

        var violations: [String] = []
        for file in files {
            for (number, line) in try Self.codeLines(at: root.appendingPathComponent(file))
            where Self.forbidden.contains(where: line.contains) {
                violations.append("\(file):\(number) \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        #expect(violations.isEmpty, "\(violations.joined(separator: "\n"))")

        // 대조군: 같은 셈이 토큰을 정의하는 곳에서는 곡선 글자를 찾는다.
        let motion = try Self.codeLines(at: Self.motionFile)
        #expect(motion.filter { line in Self.forbidden.contains(where: line.text.contains) }.count >= 3)
    }

    @Test(
        "SOT-MOTION V4 pending의 파일은 모두 있고 곡선 글자를 1번 이상 씀(다 옮겼으면 목록에서 뺀다). 대조군: 옮긴 ReviewView.swift는 같은 셈으로 0번"
    )
    func pendingListOnlyShrinks() throws {
        let files = try Self.featureFiles()
        for file in Self.pending.sorted() {
            #expect(files.contains(file), "\(file)")
            let lines = try Self.codeLines(at: Self.featuresRoot.appendingPathComponent(file))
            #expect(lines.contains { Self.isForbidden($0.text, in: file) }, "\(file)")
        }

        let review = try Self.codeLines(at: Self.featuresRoot.appendingPathComponent("Review/ReviewView.swift"))
        #expect(!review.contains { Self.isForbidden($0.text, in: "Review/ReviewView.swift") })
    }

    // MARK: - 소스 읽기

    private static func isForbidden(_ line: String, in file: String) -> Bool {
        guard forbidden.contains(where: line.contains) else { return false }
        return !allowed.contains { $0.file == file && line.contains($0.line) }
    }

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    private static var featuresRoot: URL {
        iosRoot.appendingPathComponent("Chaekmeokja/Features")
    }

    private static var motionFile: URL {
        iosRoot.appendingPathComponent("Packages/DesignSystem/Sources/DesignSystem/Components/DSMotion.swift")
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
