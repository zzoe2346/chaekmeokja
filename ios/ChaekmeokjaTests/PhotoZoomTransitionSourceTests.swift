import Foundation
import Testing

/// 문장 상세의 사진 → 전체 화면 보기 확대 전환(SEO-210). 전환은 단위로 볼 수 없어 소스(주석 뺌)로 본다.
/// 열고 닫는 상태(`openPhoto`·`closePhoto`·`isPhotoViewerPresented`)는 `HighlightPhotoTests`가 본다.
@Suite
struct PhotoZoomTransitionSourceTests {
    private static let detailPath = "Chaekmeokja/Features/HighlightDetail/HighlightDetailView.swift"
    private static let viewerPath = "Chaekmeokja/Features/HighlightDetail/PhotoViewer.swift"
    private static let motionPath = "Packages/DesignSystem/Sources/DesignSystem/Components/DSMotion.swift"

    @Test(
        "SEO-210 V1 사진을 누름 → HighlightDetailView에서 PhotoThumbnail에 .dsZoomSource(id: model.id, in: N), .dsZoomCover(isPresented: $model.isPhotoViewerPresented, sourceID: model.id, in: N) { PhotoViewer(model: model) } 1번, N은 같은 이름, .fullScreenCover( 0번"
    )
    func photoOpensFromThumbnail() throws {
        let detail = DSSource.code(try DSSource.read(Self.detailPath))

        let sourceNames = Self.captures(
            #"\.dsZoomSource\(\s*id:\s*model\.id,\s*in:\s*([A-Za-z_][A-Za-z0-9_]*)\s*\)"#, in: detail)
        let coverNames = Self.captures(
            #"\.dsZoomCover\(\s*isPresented:\s*\$model\.isPhotoViewerPresented,\s*sourceID:\s*model\.id,\s*in:\s*"#
                + #"([A-Za-z_][A-Za-z0-9_]*)\s*\)\s*\{\s*PhotoViewer\(model:\s*model\)\s*\}"#,
            in: detail)
        #expect(sourceNames.count == 1)
        #expect(coverNames.count == 1)
        #expect(DSSource.count(of: "dsZoomSource(", in: detail) == 1)
        #expect(DSSource.count(of: "dsZoomCover(", in: detail) == 1)
        let name = try #require(sourceNames.first)
        #expect(coverNames.first == name)
        // 같은 이름이 이 파일에서 네임스페이스로 선언되거나 넘겨받는다.
        let declared =
            DSSource.regexCount(of: #"@Namespace\s+(?:private\s+)?var\s+"# + name + #"\b"#, in: detail)
            + DSSource.regexCount(of: #"\b"# + name + #"\s*:\s*Namespace\.ID"#, in: detail)
        #expect(declared >= 1)

        // 출발 자리는 사진 작은 그림이다(그림에 바로 붙은 수식어 줄 안).
        let thumbnail = Self.modifierChain(after: "PhotoThumbnail(state: model.photoState)", in: detail)
        #expect(thumbnail.contains(".dsZoomSource("))

        // 사진 보기는 확대 전환 하나로만 띄운다.
        #expect(DSSource.count(of: ".fullScreenCover(", in: detail) == 0)
        #expect(DSSource.count(of: "PhotoViewer(model: model)", in: detail) == 1)
    }

    @Test(
        "SEO-210 V2 키우거나 옮긴 채 닫기 → PhotoViewer에 ZoomableImage(image: image, isZoomed: $isZoomed)·.interactiveDismissDisabled(isZoomed)·Button(role: .close) { model.closePhoto() } 1번씩. 대조군: ReviewView 원본 보기에 .interactiveDismissDisabled(isZoomed) 1번"
    )
    func zoomedPhotoClosesThroughButton() throws {
        let viewer = DSSource.code(try DSSource.read(Self.viewerPath))
        #expect(DSSource.count(of: "@State private var isZoomed", in: viewer) == 1)
        #expect(DSSource.count(of: "ZoomableImage(image: image, isZoomed: $isZoomed)", in: viewer) == 1)
        #expect(DSSource.count(of: ".interactiveDismissDisabled(isZoomed)", in: viewer) == 1)
        #expect(DSSource.count(of: ".interactiveDismissDisabled(", in: viewer) == 1)
        // 닫기 버튼은 키운 상태와 상관없이 같은 닫기를 부른다(확대 전환이 원래 자리로 줄인다).
        #expect(DSSource.count(of: "Button(role: .close) { model.closePhoto() }", in: viewer) == 1)
        #expect(DSSource.count(of: "closePhoto()", in: viewer) == 1)

        // 대조군: 같은 셈이 되짚어 보기 원본 보기의 같은 줄을 찾는다.
        let review = try #require(try DSSource.feature(named: "ReviewView.swift"))
        #expect(DSSource.count(of: ".interactiveDismissDisabled(isZoomed)", in: review) == 1)
    }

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
        "SEO-210 V4 다른 화면(카드 → 상세 등) → Chaekmeokja/ 소스(주석 뺌)에 dsZoomSource(·dsZoomCover(는 HighlightDetailView.swift에만 1번씩, matchedTransitionSource·navigationTransition( 0번. 대조군: 같은 셈이 DSMotion.swift에서 각 1번 이상"
    )
    func zoomOnlyOnDetailPhoto() throws {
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
                } else if count > 0 {
                    elsewhere.append("\(file): \(needle)")
                }
            }
        }
        #expect(elsewhere.isEmpty, "\(elsewhere.joined(separator: "\n"))")
        #expect(detailCounts["dsZoomSource("] == 1)
        #expect(detailCounts["dsZoomCover("] == 1)

        // 대조군: 같은 셈이 시스템 확대를 만드는 곳에서는 찾는다.
        let motion = DSSource.code(try DSSource.read(Self.motionPath))
        #expect(DSSource.count(of: "matchedTransitionSource", in: motion) >= 1)
        #expect(DSSource.count(of: "navigationTransition(", in: motion) >= 1)
    }

    // MARK: - 소스 읽기

    /// 정규식 첫 묶음이 잡은 글자들.
    private static func captures(_ pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range(at: 1), in: text).map { String(text[$0]) }
        }
    }

    /// `head`가 든 줄과, 그 뒤로 `.`으로 시작하는 줄(그 뷰에 붙은 수식어)을 이은 글. 없으면 빈 글.
    private static func modifierChain(after head: String, in text: String) -> String {
        let lines = text.components(separatedBy: .newlines)
        guard let start = lines.firstIndex(where: { $0.contains(head) }) else { return "" }
        var chain = [lines[start]]
        for line in lines[(start + 1)...] {
            guard line.trimmingCharacters(in: .whitespaces).hasPrefix(".") else { break }
            chain.append(line)
        }
        return chain.joined(separator: "\n")
    }
}
