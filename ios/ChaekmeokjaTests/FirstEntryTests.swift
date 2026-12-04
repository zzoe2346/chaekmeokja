import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 첫 진입 다듬기: 로그인 캐치프레이즈(L2), 로그인 위 약관 시트(T1), 시작 화면들의 바탕(서재 바탕 bg), 개발 도구 흐름.
@MainActor
@Suite
struct FirstEntryTests {
    private static let headline = "찍으면, 문장이 모여요."

    @Test(
        "FE V1 카탈로그 signIn.headline → \"찍으면, 문장이 모여요.\", SignInView가 그 키를 1번 씀. 대조군: 옛 소개 \"책에 표시한 문장을 모아 두고\"는 카탈로그 값에 없음"
    )
    func signInHeadline() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["signIn.headline"] == [Self.headline])

        let symbols = try MovedCopy.symbolValues()
        let view = try MovedCopy.read("Chaekmeokja/Features/SignIn/SignInView.swift")
        #expect(MovedCopy.usedValues(in: view, symbols: symbols).filter { $0 == Self.headline }.count == 1)

        let old = catalog.koValues.values.flatMap { $0 }.filter { $0.contains("책에 표시한 문장을 모아 두고") }
        #expect(old.isEmpty, "\(old)")
    }

    @Test(
        "FE V2 RootView → .signIn과 .agreement가 한 갈래(case .signIn, .agreement:)이고 AgreementView는 .sheet( 안에 1번. 대조군: case .agreement: 만 있는 갈래는 0번"
    )
    func agreementIsSheetOverSignIn() throws {
        let root = try MovedCopy.read("Chaekmeokja/App/RootView.swift")
        #expect(MovedCopy.count(of: "case .signIn, .agreement:", in: root) == 1)
        #expect(MovedCopy.count(of: "AgreementView(", in: root) == 1)
        let sheet = try #require(root.range(of: ".sheet("))
        let agreement = try #require(root.range(of: "AgreementView("))
        #expect(sheet.lowerBound < agreement.lowerBound)
        #expect(MovedCopy.count(of: "case .agreement:", in: root) == 0)
    }

    @Test(
        "FE V3 UpdateRequiredView·LaunchFailedView → 각 .background(DSColor.bg) 1번 이상(서재 바탕). 대조군: 바꾸기 전처럼 바탕이 없으면 0번"
    )
    func launchScreensUseLibraryBackground() throws {
        for path in [
            "Chaekmeokja/Features/Launch/UpdateRequiredView.swift",
            "Chaekmeokja/Features/Launch/LaunchFailedView.swift",
        ] {
            let source = try MovedCopy.read(path)
            #expect(MovedCopy.count(of: ".background(DSColor.bg)", in: source) >= 1, "\(path)")
        }
        #expect(MovedCopy.count(of: ".background(DSColor.bg)", in: "LoadFailedState(title: t)") == 0)
    }

    @Test(
        "FE V4 -screen signIn -state firstEntry → 로그인 화면, 개발용 로그인 → .agreement, 약관 확인 → .main. 대조군: -state standard → 개발용 로그인이 실패하고 .signIn에 남음"
    )
    func firstEntryFlowReachesMain() async throws {
        let launch = ScreenLaunch(.signIn, state: .firstEntry)
        await launch.open()
        #expect(launch.appModel.state == .signIn)
        try await launch.appModel.signInForDevelopment(name: "tester")
        #expect(launch.appModel.state == .agreement)
        try await launch.appModel.confirmAgreements()
        #expect(launch.appModel.state == .main)

        // 대조군: 다른 상태는 로그인을 받지 않는다.
        let standard = ScreenLaunch(.signIn)
        await standard.open()
        await #expect(throws: APIError.self) {
            try await standard.appModel.signInForDevelopment(name: "tester")
        }
        #expect(standard.appModel.state == .signIn)
    }
}
