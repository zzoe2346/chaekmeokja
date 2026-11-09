import APIClient
import Foundation
import OSLog
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ActionSuggestSecretTests {
    private static let sourceText = "기록은 생각을 다시 시작하게 한다"
    private static let editedText = "매일 10분 걷기"

    private static var secrets: [String] {
        [sourceText, editedText]
    }

    /// 글자 하나에 비밀 값이 들어 있으면 그 값을 돌려준다.
    private static func leaked(in texts: [String]) -> [String] {
        secrets.filter { secret in texts.contains { $0.contains(secret) } }
    }

    /// 이 프로세스가 `since` 뒤로 남긴 앱 로그(subsystem `com.chaekmeokja.app`). "<category>: <글>".
    private static func appLogs(since date: Date) throws -> [String] {
        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let entries = try store.getEntries(at: store.position(date: date))
        return entries.compactMap { $0 as? OSLogEntryLog }
            .filter { $0.subsystem == "com.chaekmeokja.app" }
            .map { "\($0.category): \($0.composedMessage)" }
    }

    @Test("ACT-01 V38 근거 문장·고친 문구로 finish 201·500·연결 실패 → 로그·오류 값에 두 글 없음. 대조군: 요청 본문엔 있음")
    func finishLeavesNoSentenceOrEditedText() async throws {
        let startedAt = Date().addingTimeInterval(-1)
        var texts: [String] = []
        let replies: [(ActionReply<[SessionSummaryAction]>, APIError?)] = [
            (.success([SessionSummaryAction(id: "ac_1", content: Self.editedText)]), nil),
            (.failure(ActionSuggestFixtures.serverError), ActionSuggestFixtures.serverError),
            (.failure(ActionSuggestFixtures.offline), ActionSuggestFixtures.offline),
        ]

        for (reply, error) in replies {
            let harness = await ActionFinishSetup.loaded(
                finish: [reply], suggestions: ActionFinishSetup.proposed(sourceText: Self.sourceText))
            let model = harness.model
            try #require(model.cards.first?.sourceTexts == [Self.sourceText])

            model.startEdit("sg_1")
            model.setEditText(Self.editedText)
            model.finishEdit()
            await model.save()
            await ActionFinishWaiting.finishCalls(harness, count: 1)
            await ActionSuggestWaiting.until { !model.isBusy }

            // 대조군: 요청 본문에는 고친 문구가 있다
            let sent = try #require(harness.suggestionAPI.finishCalls.first)
            #expect(sent.accept == [ActionAccept(suggestionId: "sg_1", content: Self.editedText)])

            if let error {
                texts.append(String(describing: error))
                texts.append(String(describing: error as Error))
            }
            texts.append(String(describing: model))
            texts.append(String(describing: model.phase))
            texts.append(String(describing: model.banner))
        }

        #expect(Self.leaked(in: texts) == [])

        await ActionSuggestWaiting.settle()
        let logs = try Self.appLogs(since: startedAt)
        #expect(Self.leaked(in: logs) == [])
    }
}
