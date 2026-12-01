import Foundation
import Testing

@Suite
struct CopyCatalogTests {
    @Test(
        "SEO-156 V1 Resources/Localizable.xcstrings를 읽으면 → sourceLanguage는 \"ko\", 키는 300개보다 많음"
    )
    func catalogIsKoreanSourceAndLarge() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.sourceLanguage == "ko")
        #expect(catalog.koValues.count > 300, "키 \(catalog.koValues.count)개")
    }

    @Test(
        "SEO-156 V2 카탈로그의 모든 키 → 점으로 나눈 lowerCamel 영어 식별자이고, 비어 있지 않은 ko 값이 있고, 값에 한글이 있음"
    )
    func everyKeyIsIdentifierWithKoreanValue() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(!catalog.koValues.isEmpty)

        let badKeys = catalog.koValues.keys.filter { !CopySupport.isKeyShape($0) }.sorted()
        #expect(badKeys.isEmpty, "키 모양이 아니다: \(badKeys)")

        let missingKo = catalog.koValues.filter { _, values in
            values.isEmpty || values.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
        #expect(missingKo.isEmpty, "ko 값이 없거나 비었다: \(missingKo.keys.sorted())")

        // 숫자 자리만 있는 값(SEO-231 책 추가 글자 수 "%1$lld / %2$lld")은 옮길 글자가 없다.
        let numbersOnly: Set<String> = ["library.add.titleCounter"]
        let noHangul = catalog.koValues.filter { key, values in
            !numbersOnly.contains(key) && values.contains { !CopySupport.hasHangul($0) }
        }
        #expect(noHangul.isEmpty, "한글 없는 값: \(noHangul.sorted { $0.key < $1.key })")
    }

    @Test(
        "SEO-156 V3 키 모양 검사 → error.network는 통과 / 한국어 문장, Error.Network, 조각 하나인 error는 거름"
    )
    func keyShapeControls() {
        #expect(CopySupport.isKeyShape("error.network"))
        #expect(CopySupport.isKeyShape("library.emptyTitle"))
        #expect(!CopySupport.isKeyShape("인터넷에 연결되어 있지 않아요"))
        #expect(!CopySupport.isKeyShape("Error.Network"))
        #expect(!CopySupport.isKeyShape("error"))
    }
}
