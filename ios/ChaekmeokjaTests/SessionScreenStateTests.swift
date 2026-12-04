import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// SEO-232가 더한 `-screen X -state Y` 상태. 세션 화면의 불러오는 중(`sessionLoading`)과 문장 0개 요약(`noSentences`)을
/// `ScreenLaunch`의 `appModel` 가짜와 화면 모델로 본다. 카탈로그 줄은 `ScreenCatalogTests`가 본다.
@MainActor
@Suite
struct SessionScreenStateTests {
    @Test(
        "SEO-232 V8 -screen reading -state sessionLoading → 세션 조회가 끝나지 않고, 취소하면 값 없이 끝남. 대조군: -state 없음 → 세션을 받음",
        .timeLimit(.minutes(1))
    )
    func readingSessionLoading() async {
        let loading = await Self.opened(.reading, state: .sessionLoading)
        let loadingAPI = loading.appModel.sessionReadingAPI

        #expect(loading.appModel.presentedSession == .reading(sessionId: ScreenLaunch.sessionId))
        let held = Task { try? await loadingAPI.session(id: ScreenLaunch.sessionId) }
        try? await Task.sleep(for: .milliseconds(300))
        held.cancel()
        let heldSession = await held.value
        #expect(heldSession == nil)

        // 대조군
        let standard = await Self.opened(.reading)
        let standardAPI = standard.appModel.sessionReadingAPI
        let standardSession = try? await standardAPI.session(id: ScreenLaunch.sessionId)
        #expect(standardSession?.id == ScreenLaunch.sessionId)
    }

    @Test(
        "SEO-232 V8 -screen actionSuggest -state sessionLoading → 제안 조회가 끝나지 않고, 취소하면 값 없이 끝남. 대조군: -state 없음 → 제안 3개",
        .timeLimit(.minutes(1))
    )
    func actionSuggestSessionLoading() async {
        let loading = await Self.opened(.actionSuggest, state: .sessionLoading)
        let loadingAPI = loading.appModel.actionSuggestionAPI

        #expect(loading.appModel.presentedSession == .action(sessionId: ScreenLaunch.sessionId))
        let held = Task { try? await loadingAPI.suggestions(sessionId: ScreenLaunch.sessionId) }
        try? await Task.sleep(for: .milliseconds(300))
        held.cancel()
        let heldSuggestions = await held.value
        #expect(heldSuggestions == nil)

        // 대조군
        let standard = await Self.opened(.actionSuggest)
        let standardAPI = standard.appModel.actionSuggestionAPI
        let standardSuggestions = try? await standardAPI.suggestions(sessionId: ScreenLaunch.sessionId)
        #expect(standardSuggestions?.suggestions.count == 3)
    }

    @Test(
        "SEO-232 V8 -screen capture -state sessionLoading → 촬영 모델이 카메라를 준비하는 중에 머묾(isPreparingCamera true, 미리 보기 없음). 대조군: -state 없음 → 준비 끝(false)",
        .timeLimit(.minutes(1))
    )
    func captureSessionLoading() async {
        let loading = await Self.opened(.capture, state: .sessionLoading)
        let loadingModel = loading.captureModel

        let preparing = Task { await loadingModel.onAppear() }
        try? await Task.sleep(for: .milliseconds(300))

        #expect(loadingModel.isPreparingCamera == true)
        #expect(loadingModel.isPreviewing == false)
        preparing.cancel()

        // 대조군
        let standard = await Self.opened(.capture)
        let standardModel = standard.captureModel
        await standardModel.onAppear()

        #expect(standardModel.isPreparingCamera == false)
    }

    @Test(
        "SEO-232 V8 -screen summary -state noSentences → 요약 savedCount 0, 제목 \"이번 독서를 마쳤어요\". 대조군: -state 없음 → savedCount 1 이상"
    )
    func summaryNoSentences() async throws {
        let none = await Self.opened(.summary, state: .noSentences)
        let noneAPI = none.appModel.sessionSummaryAPI

        #expect(none.appModel.presentedSession == .summary(sessionId: ScreenLaunch.sessionId))
        let noneSummary = try await noneAPI.summary(sessionId: ScreenLaunch.sessionId)
        #expect(noneSummary.savedCount == 0)

        let model = SummaryModel(
            sessionId: ScreenLaunch.sessionId,
            summaryAPI: noneAPI,
            sessionAPI: none.appModel.sessionReadingAPI,
            store: none.appModel.dataStore,
            onClose: { _ in }
        )
        await model.onAppear()
        #expect(model.wrapLeadText == "이번 독서를 마쳤어요")

        // 대조군
        let standard = await Self.opened(.summary)
        let standardSummary = try await standard.appModel.sessionSummaryAPI.summary(sessionId: ScreenLaunch.sessionId)
        #expect(standardSummary.savedCount > 0)
    }

    private static func opened(_ screen: Screen, state: ScreenState = .standard) async -> ScreenLaunch {
        let launch = ScreenLaunch(screen, state: state)
        await launch.open()
        return launch
    }
}
