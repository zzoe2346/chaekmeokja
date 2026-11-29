import DesignSystem
import Foundation
import SwiftUI
import Testing

/// 탭 제목 그림(`MainTabs/TabObjects.swift`)이 곡선을 직접 만들지 않고 `DSMotion` 도구로 움직이는지 본다(SEO-211, ADR 0039).
/// 튀는 곡선을 새 토큰으로 둘지 `standard`로 바꿀지는 사람이 고르므로, 토큰 이름에는 기대지 않는다.
@Suite
struct TabObjectsMotionTests {
    /// 직접 쓰면 안 되는 곡선 글자(이슈 Done when, `MotionSourceTests`와 같은 목록).
    private static let curves = [
        "withAnimation(", ".animation(", ".smooth", ".snappy", ".easeOut", ".easeIn", ".easeInOut",
        ".spring(", ".bouncy", ".linear(",
    ]

    /// 곡선을 동작 줄이기에 맞춰 고르는 `DSMotion` 도구.
    private static let motionTools = ["DSMotion.perform(", ".dsAnimation("]

    @Test(
        "SEO-211 V1 TabObjects.swift(주석 줄 뺌)의 곡선 글자 withAnimation(, .animation(, .smooth, .snappy, .easeOut, .easeIn, .spring(, .bouncy, .linear( → 0번, DSMotion.perform( 또는 .dsAnimation( 1번 이상. 대조군: 같은 셈이 DSMotion.swift에서 3번 이상"
    )
    func tabObjectsUseMotionTokensOnly() throws {
        let lines = try Self.codeLines(at: Self.tabObjectsFile)
        let violations = lines.filter { line in Self.curves.contains(where: line.text.contains) }
            .map { "\($0.number) \($0.text.trimmingCharacters(in: .whitespaces))" }
        #expect(violations.isEmpty, "\(violations.joined(separator: "\n"))")

        // 움직임을 지우지 않고 도구로 옮겼다.
        let toolLines = lines.filter { line in Self.motionTools.contains(where: line.text.contains) }
        #expect(toolLines.count >= 1)

        // 대조군: 같은 셈이 곡선을 정의하는 곳에서는 곡선 글자를 찾는다.
        let motion = try Self.codeLines(at: Self.motionFile)
        #expect(motion.filter { line in Self.curves.contains(where: line.text.contains) }.count >= 3)
    }

    @Test(
        "SEO-211 V2 MotionSourceTests.pending → 빈 집합, Features/ 아래 .swift(주석 줄 뺌, allowed 줄 뺌) 모두 MotionSourceTests.forbidden 글자 0번. 대조군: 같은 셈이 DSMotion.swift에서 1번 이상"
    )
    func pendingIsEmptyAndEveryFeatureIsMoved() throws {
        #expect(MotionSourceTests.pending.isEmpty)

        let root = Self.iosRoot.appendingPathComponent("Chaekmeokja/Features")
        let walker = try #require(FileManager.default.enumerator(atPath: root.path))
        let files = walker.compactMap { $0 as? String }.filter { $0.hasSuffix(".swift") }.sorted()
        #expect(files.contains("MainTabs/TabObjects.swift"))

        var violations: [String] = []
        for file in files {
            for (number, line) in try Self.codeLines(at: root.appendingPathComponent(file))
            where Self.isForbiddenInFeatures(line, in: file) {
                violations.append("\(file):\(number) \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        #expect(violations.isEmpty, "\(violations.joined(separator: "\n"))")

        // 대조군: 같은 셈이 곡선을 정의하는 곳에서는 글자를 찾는다.
        let motion = try Self.codeLines(at: Self.motionFile)
        #expect(motion.contains { Self.isForbiddenInFeatures($0.text, in: "Components/DSMotion.swift") })
    }

    @Test(
        "SEO-211 V3 동작 줄이기 → TabObjects.swift(주석 줄 뺌)에 accessibilityReduceMotion 0번(갈래는 DSMotion이 맡음), DSMotion.resolved(튀는 스프링, reduceMotion: true) == DSMotion.fade. 대조군: reduceMotion: false면 fade가 아님"
    )
    func reduceMotionDoesNotBounce() throws {
        let lines = try Self.codeLines(at: Self.tabObjectsFile)
        let branches = lines.filter { $0.text.contains("accessibilityReduceMotion") }.map { $0.number }
        #expect(branches.isEmpty, "\(branches)")

        // 지금 탭 제목 그림이 쓰는 것과 같은 튀는 스프링. 줄이기면 흐려짐만 남는다.
        let bouncy = Animation.spring(duration: 0.42, bounce: 0.38)
        #expect(DSMotion.resolved(bouncy, reduceMotion: true) == DSMotion.fade)
        #expect(DSMotion.resolved(bouncy, reduceMotion: false) != DSMotion.fade)
    }

    // MARK: - 소스 읽기

    /// `MotionSourceTests`의 목록으로 본 금지 글자인지. 곡선이 아닌 `allowed` 줄은 뺀다.
    private static func isForbiddenInFeatures(_ line: String, in file: String) -> Bool {
        guard MotionSourceTests.forbidden.contains(where: line.contains) else { return false }
        return !MotionSourceTests.allowed.contains { $0.file == file && line.contains($0.line) }
    }

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    private static var tabObjectsFile: URL {
        iosRoot.appendingPathComponent("Chaekmeokja/Features/MainTabs/TabObjects.swift")
    }

    private static var motionFile: URL {
        iosRoot.appendingPathComponent("Packages/DesignSystem/Sources/DesignSystem/Components/DSMotion.swift")
    }

    /// 주석 줄을 뺀 (줄 번호, 글) 목록.
    private static func codeLines(at url: URL) throws -> [(number: Int, text: String)] {
        let text = try String(contentsOf: url, encoding: .utf8)
        return text.components(separatedBy: .newlines).enumerated()
            .filter { !$0.element.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .map { (number: $0.offset + 1, text: $0.element) }
    }
}
