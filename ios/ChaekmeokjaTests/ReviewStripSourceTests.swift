import Foundation
import Testing

/// 되짚어 보기 화면이 쓰는 부품(SEO-229). 모델로 볼 수 없는 부품 쓰임만 소스로 본다.
@Suite
struct ReviewStripSourceTests {
    @Test(
        "SEO-229 V10 ReviewView → PhotoStrip( 1번 이상, style: .blurred인 PagePreview( 1번 이상. ProgressBanner(·WarningCard(·ForEach(0..<3·uploadBannerText·reviewUploadBannerDetail·digestProgress 0번"
    )
    func reviewUsesStripAndPreview() throws {
        let source = try Self.reviewView()
        let code = DSSource.codeWithoutStrings(source)

        #expect(DSSource.callCount(of: "PhotoStrip", in: code) >= 1)
        #expect(DSSource.callCount(of: "PagePreview", in: code) >= 1)
        let previews = Self.callBodies(of: "PagePreview(", in: source)
        #expect(previews.contains { $0.contains("style: .blurred") }, "\(previews)")

        #expect(DSSource.callCount(of: "ProgressBanner", in: code) == 0)
        #expect(DSSource.callCount(of: "WarningCard", in: code) == 0)
        #expect(DSSource.regexCount(of: #"ForEach\(\s*0\s*\.\.<\s*3"#, in: code) == 0)
        #expect(DSSource.wordCount(of: "uploadBannerText", in: code) == 0)
        #expect(DSSource.wordCount(of: "reviewUploadBannerDetail", in: code) == 0)
        #expect(DSSource.wordCount(of: "digestProgress", in: code) == 0)
    }

    @Test(
        "SEO-229 V11 ReviewView → .reviewOtherSentences(가 DSDisclosureRow( 안에, .reviewManualInput 버튼 뒤 옅은 .dsCapsule(), 꽉 찬 .dsCapsule(.filled) 0번, 사진 줄 힌트 .reviewOpenOriginalHint 1번 이상"
    )
    func reviewUsesDisclosureRowAndCapsule() throws {
        let source = try Self.reviewView()
        let code = DSSource.codeWithoutStrings(source)

        let rows = Self.callBodies(of: "DSDisclosureRow(", in: source)
        #expect(rows.contains { $0.contains(".reviewOtherSentences(") }, "\(rows)")

        // 직접 입력하기 버튼: `.reviewManualInput` 뒤 300자 안에 옅은 캡슐이 붙는다.
        let capsule = #"\.reviewManualInput[\s\S]{0,300}?\.dsCapsule\((\.tint)?\)"#
        #expect(DSSource.regexCount(of: capsule, in: code) >= 1)
        #expect(DSSource.count(of: ".dsCapsule(.filled)", in: code) == 0)

        #expect(DSSource.wordCount(of: "reviewOpenOriginalHint", in: code) >= 1)
    }

    // MARK: - 소스 읽기

    /// 주석을 뺀 `ReviewView.swift`(문자열은 둠).
    private static func reviewView() throws -> String {
        try #require(try DSSource.feature(named: "ReviewView.swift"), "ReviewView.swift를 하나만 찾아야 한다")
    }

    /// `opening`(끝이 `(`)이 나올 때마다 여는 괄호부터 짝 닫는 괄호까지. 문자열 리터럴 안의 괄호는 세지 않는다.
    /// 뒤따르는 끝 클로저(`{ … }`)도 붙인다.
    private static func callBodies(of opening: String, in source: String) -> [String] {
        let chars = Array(source)
        let needle = Array(opening)
        var bodies: [String] = []
        var index = 0
        while index + needle.count <= chars.count {
            let isStart =
                Array(chars[index..<index + needle.count]) == needle
                && (index == 0 || !(chars[index - 1].isLetter || chars[index - 1].isNumber || chars[index - 1] == "_"))
            guard isStart else {
                index += 1
                continue
            }
            let open = index + needle.count - 1
            guard let close = matching(chars, from: open, open: "(", close: ")") else { break }
            var end = close
            var next = close + 1
            while next < chars.count, chars[next] == " " { next += 1 }
            if next < chars.count, chars[next] == "{", let brace = matching(chars, from: next, open: "{", close: "}") {
                end = brace
            }
            bodies.append(String(chars[open...end]))
            index = open + 1
        }
        return bodies
    }

    /// `from`의 여는 글자와 짝인 닫는 글자 자리. 문자열 리터럴 안은 건너뛴다.
    private static func matching(_ chars: [Character], from start: Int, open: Character, close: Character) -> Int? {
        var depth = 0
        var inString = false
        var index = start
        while index < chars.count {
            let char = chars[index]
            if inString {
                if char == "\\" {
                    index += 2
                    continue
                }
                if char == "\"" { inString = false }
            } else if char == "\"" {
                inString = true
            } else if char == open {
                depth += 1
            } else if char == close {
                depth -= 1
                if depth == 0 { return index }
            }
            index += 1
        }
        return nil
    }
}
