import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 가입 동의 줄 모양(SEO-179): [체크] [필수 배지] [이름] ……… [꺾쇠].
/// 누르면 어디가 바뀌는지는 화면 모델과 opener로, 아이콘·배지 색·누를 영역은 소스(주석 줄 뺌)로 본다.
@Suite
@MainActor
struct AgreementRowChevronTests {
    private static let viewPath = "Chaekmeokja/Features/Agreement/AgreementView.swift"

    @Test(
        "SEO-179 V2 가입 동의 줄 이름 → 카탈로그 agreement.agreeTerms \"이용약관 동의\", agreement.agreePrivacy \"개인정보 처리방침 동의\", AgreementView에 \"이용약관에 동의해요\"·\"개인정보 처리방침에 동의해요\" 0번(글자, 쓰인 심볼 값), .agreementView 0번, 문자열 글자에 \"보기\" 0번 / 대조군: \"이용약관 동의\"·\"개인정보 처리방침 동의\" 1번씩, \"보기\"가 든 쓰인 값은 접근성 이름 \"이용약관 보기\"·\"개인정보 처리방침 보기\" 둘뿐"
    )
    func rowNamesAreShortAndViewTextIsGone() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["agreement.agreeTerms"] == ["이용약관 동의"])
        #expect(catalog.koValues["agreement.agreePrivacy"] == ["개인정보 처리방침 동의"])

        let symbols = try MovedCopy.symbolValues()
        let view = try MovedCopy.code(Self.viewPath)
        for text in ["이용약관에 동의해요", "개인정보 처리방침에 동의해요"] {
            #expect(MovedCopy.shownCount(of: text, in: view, symbols: symbols) == 0, "\(text)")
        }
        #expect(Self.regexCount(of: #"\.agreementView\b"#, in: view) == 0)
        #expect(CopySupport.literals(in: view).filter { $0.text.contains("보기") }.isEmpty)

        // 대조군: 같은 셈이 새 이름과 남은 접근성 이름은 찾는다.
        #expect(MovedCopy.shownCount(of: "이용약관 동의", in: view, symbols: symbols) == 1)
        #expect(MovedCopy.shownCount(of: "개인정보 처리방침 동의", in: view, symbols: symbols) == 1)
        let viewValues = MovedCopy.usedValues(in: view, symbols: symbols).filter { $0.contains("보기") }
        #expect(viewValues.sorted() == ["개인정보 처리방침 보기", "이용약관 보기"])
    }

    @Test(
        "SEO-179 V3 \"필수\" → AgreementView에 Text(.agreementRequired) 2번(줄마다 1번), 캡슐(.capsule 또는 Capsule()) 1번 이상, DSColor.brandTint 1번 이상, .foregroundStyle(DSColor.brand) 1번 이상 / 대조군: 카탈로그 agreement.required \"필수\", Text(.agreementAgreeAll) 1번"
    )
    func requiredIsBrandCapsuleBadge() throws {
        let view = try MovedCopy.code(Self.viewPath)
        #expect(MovedCopy.count(of: "Text(.agreementRequired)", in: view) == 2)
        #expect(MovedCopy.count(of: ".capsule", in: view) + MovedCopy.count(of: "Capsule()", in: view) >= 1)
        #expect(MovedCopy.count(of: "DSColor.brandTint", in: view) >= 1)
        #expect(MovedCopy.count(of: ".foregroundStyle(DSColor.brand)", in: view) >= 1)

        // 대조군: "모두 동의해요" 줄은 그대로 하나, "필수" 값도 그대로.
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["agreement.required"] == ["필수"])
        #expect(MovedCopy.count(of: "Text(.agreementAgreeAll)", in: view) == 1)
    }

    @Test(
        "SEO-179 V4 이용약관 줄 꺾쇠 → 앱 안 시트에 /terms, 개인정보 처리방침 줄 꺾쇠 → /privacy, 시스템 opener 0번, 두 체크 값 그대로 / viewButton 본문에 Image(systemName: \"chevron.right\") 1번, termsAgreed·privacyAgreed 0번, viewButton(action: model.openTerms)·(action: model.openPrivacy) 1번씩이고 체크 버튼의 label: 안이 아님 / 대조군: 체크(termsAgreed·privacyAgreed 바꿈) → 체크만 바뀌고 시트 그대로"
    )
    func chevronOpensDocumentAndRestTogglesCheck() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = InAppLegalHarness(meAgreements: nil, defaults: storage.defaults)
        await harness.model.start()
        try #require(harness.model.state == .agreement)
        let screen = AgreementModel(appModel: harness.model, urlOpener: harness.model.urlOpener)
        let terms = URL(string: "https://chaekmeokja.jeongseonghun.com/terms")
        let privacy = URL(string: "https://chaekmeokja.jeongseonghun.com/privacy")

        // 켜진 것과 꺼진 것을 섞어 어느 쪽으로도 바뀌지 않는지 본다.
        screen.termsAgreed = true
        screen.privacyAgreed = false

        screen.openTerms()
        #expect(harness.pages.urls == [terms])
        #expect(screen.termsAgreed == true)
        #expect(screen.privacyAgreed == false)

        screen.openPrivacy()
        #expect(harness.pages.urls == [terms, privacy])
        #expect(screen.termsAgreed == true)
        #expect(screen.privacyAgreed == false)
        #expect(harness.system.openedURLs.isEmpty)

        // 대조군: 줄의 나머지(체크 버튼)는 체크만 바꾼다.
        screen.termsAgreed.toggle()
        screen.privacyAgreed.toggle()
        #expect(screen.termsAgreed == false)
        #expect(screen.privacyAgreed == true)
        #expect(harness.pages.urls.count == 2)
        #expect(harness.system.openedURLs.isEmpty)

        // 꺾쇠는 체크 버튼 밖의 따로 된 버튼이다.
        let view = try MovedCopy.code(Self.viewPath)
        let body = try #require(MovedCopy.block(after: "func viewButton", in: view), "func viewButton 없음")
        #expect(MovedCopy.count(of: "Image(systemName: \"chevron.right\")", in: body) == 1)
        #expect(MovedCopy.count(of: "termsAgreed", in: body) == 0)
        #expect(MovedCopy.count(of: "privacyAgreed", in: body) == 0)
        for call in ["viewButton(action: model.openTerms)", "viewButton(action: model.openPrivacy)"] {
            #expect(MovedCopy.count(of: call, in: view) == 1, "\(call)")
            let heads = MovedCopy.enclosingHeads(ofFirstLineContaining: call, in: view)
            #expect(!heads.isEmpty, "\(call)을 감싼 줄을 찾지 못했다")
            #expect(heads.allSatisfy { !$0.contains("label:") && !$0.contains("Button(") }, "\(call): \(heads)")
        }
    }

    @Test(
        "SEO-179 V5 꺾쇠 VoiceOver 이름 → 카탈로그 agreement.viewTerms \"이용약관 보기\", agreement.viewPrivacy \"개인정보 처리방침 보기\", viewButton(action: model.openTerms) 식에 .agreementViewTerms, openPrivacy 식에 .agreementViewPrivacy / viewButton 본문에 chevron.right, 누를 영역 너비·높이 DSSpacing.tapMin(44) 이상"
    )
    func chevronHasNameAndTapArea() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["agreement.viewTerms"] == ["이용약관 보기"])
        #expect(catalog.koValues["agreement.viewPrivacy"] == ["개인정보 처리방침 보기"])

        let view = try MovedCopy.code(Self.viewPath)
        let pairs = [
            ("viewButton(action: model.openTerms)", ".accessibilityLabel(String(localized: .agreementViewTerms))"),
            ("viewButton(action: model.openPrivacy)", ".accessibilityLabel(String(localized: .agreementViewPrivacy))"),
        ]
        for (call, label) in pairs {
            let expression = try #require(
                MovedCopy.standaloneRanges(of: call, in: view).first.map {
                    MovedCopy.viewExpression(from: $0.lowerBound, in: view)
                },
                "\(call) 없음")
            #expect(MovedCopy.count(of: label, in: expression) == 1, "\(call): \(expression)")
        }

        let body = try #require(MovedCopy.block(after: "func viewButton", in: view), "func viewButton 없음")
        #expect(MovedCopy.count(of: "\"chevron.right\"", in: body) == 1)
        #expect(Self.regexCount(of: #"\b(minWidth|width):\s*DSSpacing\.tapMin\b"#, in: body) >= 1)
        #expect(Self.regexCount(of: #"\b(minHeight|height):\s*DSSpacing\.tapMin\b"#, in: body) >= 1)
        #expect(DSSpacing.tapMin >= 44)
    }

    // MARK: - 도우미

    private static func regexCount(of pattern: String, in text: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return -1 }
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }
}
