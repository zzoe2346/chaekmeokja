import Foundation
import Testing

/// 화면이 직접 그리던 행·카드·타일·경고 바탕을 DesignSystem 컴포넌트로 바꿨는지 소스(주석 뺌)로 본다(SEO-172).
@Suite
struct DesignSystemAdoptionSourceTests {
    @Test(
        "SEO-172 V1 ReviewView → SelectRow( 1번 이상, func bundleRow( 0번, func rowLabel( 0번, checkMark( 0번, .sentenceStyle( 0번 / 대조군: 같은 셈이 func joinSlot( 1번, func joinButton( 1번을 찾음"
    )
    func reviewUsesSelectRow() throws {
        let review = try #require(try DSSource.feature(named: "ReviewView.swift"), "ReviewView.swift를 하나만 찾아야 한다")
        #expect(DSSource.callCount(of: "SelectRow", in: review) >= 1)
        #expect(DSSource.count(of: "func bundleRow(", in: review) == 0)
        #expect(DSSource.count(of: "func rowLabel(", in: review) == 0)
        #expect(DSSource.callCount(of: "checkMark", in: review) == 0)
        #expect(DSSource.count(of: ".sentenceStyle(", in: review) == 0)

        // 대조군: 이음 칸은 화면에 남는다(머지된 REV-04 V5가 본다).
        #expect(DSSource.count(of: "func joinSlot(", in: review) == 1)
        #expect(DSSource.count(of: "func joinButton(", in: review) == 1)
    }

    @Test(
        "SEO-172 V2 MySentencesView → SentenceCard( 1번 이상, placement: .list 1번 이상 / ios/Chaekmeokja 소스 전체에 struct MySentenceCard 0번. 대조군: 같은 셈이 MySentencesView.swift의 struct MySentencesView 1번을 찾음"
    )
    func mySentencesUseSentenceCard() throws {
        let view = try #require(
            try DSSource.feature(named: "MySentencesView.swift"), "MySentencesView.swift를 하나만 찾아야 한다")
        #expect(DSSource.callCount(of: "SentenceCard", in: view) >= 1)
        #expect(DSSource.count(of: "placement: .list", in: view) >= 1)

        let app = DSSource.appURL
        let files = try CopySupport.swiftFiles(under: app)
        #expect(files.count >= 50, "앱 소스를 읽지 못했다: \(files.count)개")
        var declared: [String] = []
        for path in files {
            let source = DSSource.code(
                try String(contentsOfFile: app.appendingPathComponent(path).path, encoding: .utf8))
            if DSSource.regexCount(of: #"\bstruct\s+MySentenceCard\b"#, in: source) > 0 {
                declared.append(path)
            }
        }
        #expect(declared.isEmpty, "struct MySentenceCard가 있는 파일: \(declared)")

        // 대조군: 같은 셈이 화면 구조체 선언은 찾는다.
        #expect(DSSource.regexCount(of: #"\bstruct\s+MySentencesView\b"#, in: view) == 1)
    }

    @Test(
        "SEO-172 V3 DS Components에 public struct DSIconTile 1번 / SignInView, UpdateRequiredView, NotifyAskSheet마다 DSIconTile( 1번 이상, 타일 바탕 직접 그리기 0번. 대조군: SignInView에 DSColor.logoBackground 1번 이상"
    )
    func iconTileUsedByThreeScreens() throws {
        let tile = DSSource.code(
            try DSSource.read("Packages/DesignSystem/Sources/DesignSystem/Components/DSIconTile.swift"))
        #expect(DSSource.regexCount(of: #"public\s+struct\s+DSIconTile\b"#, in: tile) == 1)

        for name in ["SignInView.swift", "UpdateRequiredView.swift", "NotifyAskSheet.swift"] {
            let source = try #require(try DSSource.feature(named: name), "\(name)를 하나만 찾아야 한다")
            #expect(DSSource.callCount(of: "DSIconTile", in: source) >= 1, "\(name)의 DSIconTile(")
            #expect(DSSource.count(of: ".background(DSColor.brandTint, in:", in: source) == 0, "\(name)의 brandTint 바탕")
            #expect(
                DSSource.count(of: ".background(DSColor.logoBackground, in:", in: source) == 0,
                "\(name)의 logoBackground 바탕")
        }

        // 대조군: 로그인 타일은 로고 바탕색을 타일에 넘긴다.
        let signIn = try #require(try DSSource.feature(named: "SignInView.swift"))
        #expect(DSSource.count(of: "DSColor.logoBackground", in: signIn) >= 1)
    }

    @Test(
        "SEO-172 V8 ActionSuggestView → DSWarningBox( 1번 이상, DSColor.warningTint 0번 / 대조군: DS WarningCard.swift에는 DSColor.warningTint 1번 이상"
    )
    func actionSuggestUsesWarningBox() throws {
        let suggest = try #require(
            try DSSource.feature(named: "ActionSuggestView.swift"), "ActionSuggestView.swift를 하나만 찾아야 한다")
        #expect(DSSource.callCount(of: "DSWarningBox", in: suggest) >= 1)
        #expect(DSSource.count(of: "DSColor.warningTint", in: suggest) == 0)

        // 대조군: 경고 바탕은 DS 안에서 그린다.
        let card = DSSource.code(
            try DSSource.read("Packages/DesignSystem/Sources/DesignSystem/Components/WarningCard.swift"))
        #expect(DSSource.count(of: "DSColor.warningTint", in: card) >= 1)
    }
}
