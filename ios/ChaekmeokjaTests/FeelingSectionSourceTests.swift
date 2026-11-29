import Foundation
import Testing

/// "내 감상" 칸(SEO-207) 중 화면 모델로 볼 수 없는 것: 소제목 옆 도움말 없음, 감정 직접 쓰기 없음, 상한 연결.
/// 소스 글자를 보는 판정이라 약하다(`tests.md`). 줄마다 같은 셈이 다른 파일에서는 찾는 대조군을 둔다.
@Suite
struct FeelingSectionSourceTests {
    private static var feelingURL: URL {
        DSSource.appURL.appendingPathComponent("Features/Feeling", isDirectory: true)
    }

    /// `Features/Feeling/` 아래 .swift를 주석을 빼고 모두 이어 붙인 것(문자열은 둔다).
    private static func feelingCode() throws -> (files: [String], code: String) {
        let files = try CopySupport.swiftFiles(under: feelingURL)
        var code = ""
        for path in files {
            let source = try String(contentsOf: feelingURL.appendingPathComponent(path), encoding: .utf8)
            code += DSSource.code(source) + "\n"
        }
        return (files, code)
    }

    /// 도움말로 쓰는 기호와 도구.
    private static let helpPatterns = [
        #"questionmark"#, #"info\.circle"#, #"lightbulb"#, #"\.help\("#, #"\.popover\("#, #"\bTipView\b"#,
        #"\.popoverTip\("#,
    ]

    private static func helpCount(in code: String) -> Int {
        helpPatterns.map { DSSource.regexCount(of: $0, in: code) }.reduce(0, +)
    }

    @Test(
        "SEO-207 V25 Features/Feeling 소스 → 도움말(questionmark, info.circle, .help, .popover, TipView) 0번, 문구에 울림·어떤 마음이었나요·한 줄 감상. 대조군: 같은 셈이 LibraryView에서는 찾음"
    )
    func subtitlesHaveNoHelp() throws {
        let (files, code) = try Self.feelingCode()
        #expect(!files.isEmpty, "Features/Feeling/ 아래 .swift가 없다")
        #expect(DSSource.callCount(of: "DSLevelSlider", in: code) >= 1)
        #expect(DSSource.callCount(of: "DSChip", in: code) >= 1)

        #expect(Self.helpCount(in: code) == 0, "Features/Feeling에 도움말이 있다")

        let catalog = try CopySupport.loadCatalog()
        let values = catalog.koValues.values.flatMap { $0 }
        #expect(values.contains("울림"))
        #expect(values.contains { $0.contains("어떤 마음이었나요") })
        #expect(values.contains("한 줄 감상"))

        // 대조군: 같은 셈이 도움말 기호를 쓰는 화면은 찾는다.
        let library = DSSource.code(try DSSource.read("Chaekmeokja/Features/Library/LibraryView.swift"))
        #expect(Self.helpCount(in: library) >= 1)
    }

    @Test(
        "SEO-207 V26 Features/Feeling 소스 → 감정 칩은 DSChip .choice만, 더하기 칩(kind: .add, 직접 쓰기) 0번. 대조군: 같은 셈이 ComponentGallery의 직접 쓰기 칩은 찾음"
    )
    func emotionChipsHaveNoAddChip() throws {
        let (files, code) = try Self.feelingCode()
        #expect(!files.isEmpty, "Features/Feeling/ 아래 .swift가 없다")
        let addChip = #"kind:\s*\.add\b"#

        #expect(DSSource.regexCount(of: #"\.choice\("#, in: code) >= 1)
        #expect(DSSource.regexCount(of: addChip, in: code) == 0)

        let gallery = DSSource.code(
            try DSSource.read("Packages/DesignSystem/Sources/DesignSystem/Gallery/ComponentGallery.swift"))
        #expect(DSSource.regexCount(of: addChip, in: gallery) >= 1)
    }

    @Test(
        "SEO-207 V27 HighlightDetailView → 모델에 feelingMemoMaxLength: appModel.config?.feelingMemoMaxLength를 넘김. 대조군: 같은 셈이 editMaxLength: appModel.config?.highlightEditMaxLength는 찾음"
    )
    func viewPassesFeelingMemoMaxLength() throws {
        let view = DSSource.code(try DSSource.read("Chaekmeokja/Features/HighlightDetail/HighlightDetailView.swift"))

        #expect(
            DSSource.regexCount(of: #"feelingMemoMaxLength:\s*appModel\.config\?\.feelingMemoMaxLength\b"#, in: view)
                == 1)
        #expect(
            DSSource.regexCount(of: #"editMaxLength:\s*appModel\.config\?\.highlightEditMaxLength\b"#, in: view) == 1)
    }
}
