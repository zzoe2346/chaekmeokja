import Foundation
import Testing

/// 화면별 이슈에 들어가지 않은 문구 바꾸기와 옛 말을 카탈로그 ko 값으로 본다(SEO-234).
@Suite
struct RemainingCopyTests {
    /// 개수 자리 바로 뒤 "장"이 "사진 " 없이 쓰여도 되는 키. 이름이 따로 있는 칸과 한도 문구다.
    private static let bareCountKeys: [(key: String, reason: String)] = [
        ("summary.photoCount", "독서 끝 통계 칸. 라벨 \"찍은 사진\"이 따로 붙는다"),
        ("capture.photoLimit", "한도 문구 \"…%lld장까지…\". 앞 말이 \"이번 독서에서는\"이다"),
    ]

    /// 다시 들어오면 안 되는 옛 말.
    private static let oldWords = ["먹은 문장", "소화", "이번 독서 사진", "번째 사진이에요", "탭해서 원본 보기"]

    /// `%lld`, `%1$lld` 같은 개수 자리 바로 뒤의 "장".
    private static let countThenJang = #"%(?:[0-9]+\$)?lld장"#

    @Test(
        "SEO-234 V3 카탈로그 settings.licensesNotoSerifNote → \"문장과 제목 글꼴. SIL Open Font License 1.1\", \"문장 본문 글꼴\"이 든 값 0개. 대조군: OpenSourceLicensesView가 그 키를 씀"
    )
    func licenseNoteNamesTitleFont() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["settings.licensesNotoSerifNote"] == ["문장과 제목 글꼴. SIL Open Font License 1.1"])
        #expect(try MovedCopy.catalogKeys(containing: "문장 본문 글꼴").isEmpty)

        let view = try MovedCopy.code("Chaekmeokja/Features/Settings/OpenSourceLicensesView.swift")
        #expect(MovedCopy.count(of: ".settingsLicensesNotoSerifNote", in: view) >= 1)
    }

    @Test(
        "SEO-234 V7 카탈로그 ko 값의 %lld장·%1$lld장 → 바로 앞이 \"사진 \"(예외 summary.photoCount, capture.photoLimit). 대조군: \"사진 %lld장\" 꼴 값 1개 이상, 예외 키마다 그 꼴이 있음"
    )
    func photoCountReadsSajinNJang() throws {
        let catalog = try CopySupport.loadCatalog()
        let regex = try NSRegularExpression(pattern: Self.countThenJang)
        let exempt = Set(Self.bareCountKeys.map(\.key))

        var offenders: [String] = []
        var withSajin = 0
        for (key, values) in catalog.koValues {
            for value in values {
                let text = value as NSString
                for match in regex.matches(in: value, range: NSRange(location: 0, length: text.length)) {
                    let start = max(match.range.location - 3, 0)
                    let before = text.substring(with: NSRange(location: start, length: match.range.location - start))
                    if before == "사진 " {
                        withSajin += 1
                    } else if !exempt.contains(key) {
                        offenders.append("\(key): \(value)")
                    }
                }
            }
        }
        #expect(offenders.isEmpty, "\(offenders.sorted())")

        // 대조군
        #expect(withSajin >= 1)
        for (key, reason) in Self.bareCountKeys {
            let values = catalog.koValues[key] ?? []
            #expect(
                values.contains { $0.range(of: Self.countThenJang, options: .regularExpression) != nil },
                "\(key) (\(reason))")
        }
    }

    @Test(
        "SEO-234 V8 카탈로그 ko 값에서 사진 순서 → \"번째 사진\" 꼴만, \"번째 사진이에요\" 0개, \"사진 %lld번째\" 꼴 0개. 대조군: \"%lld번째 사진\"이 든 값 1개 이상"
    )
    func photoOrderReadsNthSajin() throws {
        let catalog = try CopySupport.loadCatalog()
        let values = catalog.koValues.values.flatMap { $0 }
        try #require(values.count > 100, "카탈로그를 읽지 못했다: \(values.count)개")

        #expect(values.filter { $0.contains("번째 사진이에요") }.isEmpty)
        let photoThenOrder = #"사진\s*%(?:[0-9]+\$)?lld\s*번째"#
        #expect(values.filter { $0.range(of: photoThenOrder, options: .regularExpression) != nil }.isEmpty)

        // 대조군
        let nthPhoto = #"%(?:[0-9]+\$)?lld번째 사진"#
        #expect(values.filter { $0.range(of: nthPhoto, options: .regularExpression) != nil }.count >= 1)
    }

    @Test(
        "SEO-234 V9 카탈로그 ko 값에 \"먹은 문장\", \"소화\", \"이번 독서 사진\", \"번째 사진이에요\", \"탭해서 원본 보기\" 0개. 대조군: 같은 읽기로 \"남긴 문장\"이 든 값 1개 이상"
    )
    func oldWordsAreGone() throws {
        for word in Self.oldWords {
            #expect(try MovedCopy.catalogKeys(containing: word).isEmpty, "\(word)")
        }

        // 대조군
        #expect(try MovedCopy.catalogKeys(containing: "남긴 문장").count >= 1)
    }
}
