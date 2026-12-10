import Foundation
import Testing

/// 되짚어 보기 화면이 쓰지 않는 부품. 모델로 볼 수 없는 부품 쓰임만 소스로 본다.
@Suite
struct ReviewStripSourceTests {
    @Test(
        "V10 ReviewView → ProgressBanner(·WarningCard(·ForEach(0..<3·uploadBannerText·reviewUploadBannerDetail·digestProgress 0번"
    )
    func reviewUsesStripAndPreview() throws {
        let source = try Self.reviewView()
        let code = DSSource.codeWithoutStrings(source)

        #expect(DSSource.callCount(of: "ProgressBanner", in: code) == 0)
        #expect(DSSource.callCount(of: "WarningCard", in: code) == 0)
        #expect(DSSource.regexCount(of: #"ForEach\(\s*0\s*\.\.<\s*3"#, in: code) == 0)
        #expect(DSSource.wordCount(of: "uploadBannerText", in: code) == 0)
        #expect(DSSource.wordCount(of: "reviewUploadBannerDetail", in: code) == 0)
        #expect(DSSource.wordCount(of: "digestProgress", in: code) == 0)
    }

    @Test(
        "V11 ReviewView → 꽉 찬 .dsCapsule(.filled) 0번"
    )
    func reviewUsesDisclosureRowAndCapsule() throws {
        let source = try Self.reviewView()
        let code = DSSource.codeWithoutStrings(source)

        #expect(DSSource.count(of: ".dsCapsule(.filled)", in: code) == 0)
    }

    // MARK: - 소스 읽기

    /// 주석을 뺀 `ReviewView.swift`(문자열은 둠).
    private static func reviewView() throws -> String {
        try #require(try DSSource.feature(named: "ReviewView.swift"), "ReviewView.swift를 하나만 찾아야 한다")
    }
}
