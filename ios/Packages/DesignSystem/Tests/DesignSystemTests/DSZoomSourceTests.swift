import Foundation
import Testing

/// 확대 전환(SEO-210)은 `DSMotion.swift` 안의 `dsZoomSource`·`dsZoomCover`로만 만든다(ADR 0039).
/// 화면 전환은 보이지 않아 소스(주석 줄 뺌)로 본다. 곡선 이름이나 숫자는 세지 않는다.
@Suite
struct DSZoomSourceTests {
    private static let motionPath = "Components/DSMotion.swift"

    @Test(
        "SEO-210 V6 사진 자리에서 커지는 확대 → DSMotion.swift(주석 줄 뺌)에 func dsZoomSource(·func dsZoomCover 1번씩, matchedTransitionSource(id:·.navigationTransition(.zoom(sourceID:·.fullScreenCover( 1번 이상"
    )
    func motionFileBuildsSystemZoom() throws {
        let motion = try Self.code(of: Self.motionPath)
        #expect(Self.count(of: "func dsZoomSource(", in: motion) == 1)
        #expect(Self.count(of: "func dsZoomCover", in: motion) == 1)
        #expect(Self.count(of: "matchedTransitionSource(id:", in: motion) >= 1)
        #expect(Self.count(of: ".navigationTransition(.zoom(sourceID:", in: motion) >= 1)
        #expect(Self.count(of: ".fullScreenCover(", in: motion) >= 1)
    }

    @Test(
        "SEO-210 V7 동작 줄이기 → DSMotion.swift(주석 줄 뺌)가 resolved(reduceMotion:를 선언 밖에서 1번 이상 부르고 DSTransition.fade를 1번 이상 씀. 대조군: 같은 셈이 resolved 선언 1번을 찾음"
    )
    func zoomCoverFadesWhenReduced() throws {
        let motion = try Self.code(of: Self.motionPath)
        let declarations = Self.count(of: "func resolved(reduceMotion:", in: motion)
        let mentions = Self.count(of: "resolved(reduceMotion:", in: motion)
        #expect(mentions - declarations >= 1)
        #expect(Self.count(of: "DSTransition.fade", in: motion) >= 1)
        #expect(Self.count(of: "accessibilityReduceMotion", in: motion) >= 1)

        // 대조군: 같은 셈이 DSZoomStyle의 resolved 선언을 찾는다.
        #expect(declarations == 1)
    }

    @Test(
        "SEO-210 V8 DesignSystem 소스(DSMotion.swift 빼고, 주석 줄 뺌)에 matchedTransitionSource·navigationTransition( 0번. 대조군: 같은 셈이 DSMotion.swift에서는 각 1번 이상"
    )
    func zoomLivesOnlyInMotionFile() throws {
        let files = try Self.sourceFiles().filter { $0 != Self.motionPath }
        #expect(files.count >= 10)

        var found: [String] = []
        for file in files {
            let code = try Self.code(of: file)
            for needle in ["matchedTransitionSource", "navigationTransition("] where code.contains(needle) {
                found.append("\(file): \(needle)")
            }
        }
        #expect(found.isEmpty, "\(found.joined(separator: "\n"))")

        // 대조군: 같은 셈이 DSMotion.swift에서는 찾는다.
        let motion = try Self.code(of: Self.motionPath)
        #expect(Self.count(of: "matchedTransitionSource", in: motion) >= 1)
        #expect(Self.count(of: "navigationTransition(", in: motion) >= 1)
    }

    // MARK: - 소스 읽기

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

    /// 주석 줄을 뺀 소스.
    private static func code(of file: String) throws -> String {
        let text = try String(contentsOf: sourceRoot.appendingPathComponent(file), encoding: .utf8)
        return text.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
