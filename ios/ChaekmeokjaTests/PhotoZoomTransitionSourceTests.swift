import Foundation
import Testing

/// 문장 상세의 사진 → 전체 화면 보기 확대 전환. 전환은 단위로 볼 수 없어 소스(주석 뺌)로 본다.
/// 열고 닫는 상태(`openPhoto`·`closePhoto`·`isPhotoViewerPresented`)는 `HighlightPhotoTests`가 본다.
@Suite
struct PhotoZoomTransitionSourceTests {
    private static let motionPath = "Packages/DesignSystem/Sources/DesignSystem/Components/DSMotion.swift"

    @Test(
        "SEO-210 V3 동작 줄이기 → HighlightDetail 폴더(주석 뺌)에 accessibilityReduceMotion·DSZoomStyle·DSMotion.isReduced 0번(갈래는 dsZoomCover가 맡음). 대조군: DSMotion.swift에 DSZoomStyle 1번 이상, accessibilityReduceMotion 1번 이상"
    )
    func detailLeavesReduceMotionToZoomCover() throws {
        let folder = CopySupport.featuresURL.appendingPathComponent("HighlightDetail", isDirectory: true)
        let files = try CopySupport.swiftFiles(under: folder)
        #expect(files.contains("HighlightDetailView.swift"))
        #expect(files.contains("PhotoViewer.swift"))

        var found: [String] = []
        for file in files {
            let code = DSSource.code(try String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8))
            let needles = ["accessibilityReduceMotion", "DSZoomStyle", "DSMotion.isReduced"]
            for needle in needles where code.contains(needle) {
                found.append("\(file): \(needle)")
            }
        }
        #expect(found.isEmpty, "\(found.joined(separator: "\n"))")

        // 대조군: 같은 읽기로 DSMotion.swift에서는 줄이기 갈래를 찾는다.
        let motion = DSSource.code(try DSSource.read(Self.motionPath))
        #expect(DSSource.count(of: "DSZoomStyle", in: motion) >= 1)
        #expect(DSSource.count(of: "accessibilityReduceMotion", in: motion) >= 1)
    }

    @Test(
        "SEO-210 V4 다른 화면(카드 → 상세 등) → Chaekmeokja/ 소스(주석 뺌)에 dsZoomSource(·dsZoomCover(는 HighlightDetailView.swift에만 1번 이상씩, matchedTransitionSource·navigationTransition( 0번. 대조군: 같은 셈이 DSMotion.swift에서 각 1번 이상"
    )
    func zoomOnlyOnDetailPhoto() throws {
        // 책 표지 → 책 상세의 출발 자리(`bookZoomSource`)는 여기 한 곳에서만 건다(ADR 0039, 2026-12-14).
        let files = try CopySupport.swiftFiles(under: DSSource.appURL)
        #expect(files.count >= 50)
        #expect(files.contains("Features/HighlightDetail/HighlightDetailView.swift"))

        var elsewhere: [String] = []
        var detailCounts: [String: Int] = [:]
        for file in files {
            let code = DSSource.code(try DSSource.read("Chaekmeokja/\(file)"))
            for needle in ["matchedTransitionSource", "navigationTransition("] where code.contains(needle) {
                elsewhere.append("\(file): \(needle)")
            }
            for needle in ["dsZoomSource(", "dsZoomCover("] {
                let count = DSSource.count(of: needle, in: code)
                if file == "Features/HighlightDetail/HighlightDetailView.swift" {
                    detailCounts[needle] = count
                } else if count > 0, !(file == Self.bookZoomPath && needle == "dsZoomSource(") {
                    elsewhere.append("\(file): \(needle)")
                }
            }
        }
        #expect(elsewhere.isEmpty, "\(elsewhere.joined(separator: "\n"))")
        #expect((detailCounts["dsZoomSource("] ?? 0) >= 1)
        #expect((detailCounts["dsZoomCover("] ?? 0) >= 1)

        // 대조군: 같은 셈이 시스템 확대를 만드는 곳에서는 찾는다.
        let motion = DSSource.code(try DSSource.read(Self.motionPath))
        #expect(DSSource.count(of: "matchedTransitionSource", in: motion) >= 1)
        #expect(DSSource.count(of: "navigationTransition(", in: motion) >= 1)
    }

    private static let bookZoomPath = "Features/MainTabs/AppRouteDestination.swift"
}
