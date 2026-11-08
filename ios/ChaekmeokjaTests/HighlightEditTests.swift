import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct HighlightEditTests {
    private typealias Fixtures = HighlightDetailFixtures

    @Test(
        "MY-05 V62 /app-config의 highlightEditMaxLength 2000 → 새 AppConfigStore 인스턴스가 2000을 읽음"
    )
    func storesEditMaxLength() throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let config = AppConfig(
            minSupportedVersion: "1.0.0",
            agreements: LaunchFixtures.currentAgreements,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            highlightEditMaxLength: 2000
        )

        AppConfigStore(defaults: storage.defaults).saveConfig(config)

        let loaded = try #require(AppConfigStore(defaults: storage.defaults).loadConfig())
        #expect(loaded.highlightEditMaxLength == 2000)
    }

    @Test(
        "MY-05 V26 지금 글 그대로 → 저장 꺼짐 / 공백만 → 꺼짐 / highlightEditMaxLength(5로 둠) 5자 → 켜짐, 6자 → 꺼짐 / 대조군: 이모지 섞인 5자 → 켜짐"
    )
    func saveEnabledOnlyForValidChangedText() async throws {
        let harness = EditHarness(
            detail: Fixtures.detail(text: "작은 습관"),
            editAPI: EditFakeHighlightAPI(.success(Fixtures.detail(text: "다섯글자다"))),
            editMaxLength: 5
        )
        await harness.model.onAppear()

        harness.model.startEdit()

        let model = harness.model
        #expect(model.isEditSheetPresented)
        #expect(model.editText == "작은 습관")
        // 지금 글 그대로
        #expect(!model.canSaveEdit)

        // 공백만
        model.editText = "   "
        #expect(!model.canSaveEdit)
        model.editText = " \n "
        #expect(!model.canSaveEdit)

        // 5자 → 켜짐, 6자 → 꺼짐
        model.editText = "다섯글자다"
        #expect(model.canSaveEdit)
        model.editText = "여섯글자에요"
        #expect(!model.canSaveEdit)

        // 대조군: 이모지 섞인 5자(Character 5개)
        model.editText = "좋아요👍🏻!"
        #expect(model.editText.count == 5)
        #expect(model.canSaveEdit)
        #expect(harness.editAPI.editCount == 0)
    }

    @Test(
        "MY-05 V27 \"  새 글  \" 저장 → PATCH 본문 editedText \"새 글\", editMethod \"manual\". 200 → 시트 닫힘, 상세 글이 응답 text, .edited 1번"
    )
    func savesTrimmedManualEdit() async throws {
        let response = Fixtures.detail(id: "hl_1", text: "새 글", page: 132)
        let harness = EditHarness(
            detail: Fixtures.detail(id: "hl_1", text: "작은 습관이 큰 차이를 만든다", page: 132),
            editAPI: EditFakeHighlightAPI(.success(response))
        )
        await harness.model.onAppear()
        harness.model.startEdit()
        harness.model.editText = "  새 글  "

        await harness.model.saveEdit()

        #expect(harness.editAPI.calls == [EditCall(id: "hl_1", text: "새 글", method: .manual)])
        #expect(!harness.model.isEditSheetPresented)
        #expect(harness.model.detail?.text == "새 글")
        #expect(harness.model.detail == response)
        #expect(harness.model.editError == nil)
        #expect(harness.recorder.changes == [.edited(id: "hl_1", text: "새 글", page: 132)])
    }

    @Test(
        "MY-05 V28 응답 전 저장 두 번 → PATCH 1번 / 422 → 서버 message, 시트 그대로 / 연결 실패 → \"인터넷에 연결되어 있지 않아요\", 시트 그대로. 대조군: 실패 뒤 다시 저장 → PATCH 합 2번"
    )
    func blocksDoubleSaveAndKeepsSheetOnFailure() async throws {
        // 응답 전 저장 두 번
        let held = EditHarness(
            editAPI: EditFakeHighlightAPI(holdFirst: true, .success(Fixtures.detail(text: "새 글")))
        )
        await held.model.onAppear()
        held.model.startEdit()
        held.model.editText = "새 글"

        let first = Task { await held.model.saveEdit() }
        await held.waitForEditCalls(1)
        #expect(!held.model.canSaveEdit)
        await held.model.saveEdit()
        #expect(held.editAPI.editCount == 1)
        held.editAPI.release()
        await first.value
        #expect(held.editAPI.editCount == 1)
        #expect(held.recorder.changes.count == 1)

        // 422 → 서버 message, 시트 그대로. 대조군: 다시 저장 → PATCH 합 2번
        let invalid = EditHarness(
            editAPI: EditFakeHighlightAPI(
                .failure(EditFixtures.validationFailed), .success(Fixtures.detail(text: "새 글")))
        )
        await invalid.model.onAppear()
        invalid.model.startEdit()
        invalid.model.editText = "새 글"

        await invalid.model.saveEdit()

        #expect(invalid.model.editError == "문장은 2000자까지 쓸 수 있어요")
        #expect(invalid.model.isEditSheetPresented)
        #expect(invalid.model.editText == "새 글")
        #expect(invalid.recorder.changes.isEmpty)
        #expect(invalid.editAPI.editCount == 1)

        await invalid.model.saveEdit()
        #expect(invalid.editAPI.editCount == 2)

        // 연결 실패 → 안내, 시트 그대로. 대조군: 다시 저장 → PATCH 합 2번
        let offline = EditHarness(
            editAPI: EditFakeHighlightAPI(.failure(EditFixtures.offline), .success(Fixtures.detail(text: "새 글")))
        )
        await offline.model.onAppear()
        offline.model.startEdit()
        offline.model.editText = "새 글"

        await offline.model.saveEdit()

        #expect(offline.model.editError == "인터넷에 연결되어 있지 않아요")
        #expect(offline.model.isEditSheetPresented)
        #expect(offline.model.editText == "새 글")
        #expect(offline.recorder.changes.isEmpty)
        #expect(offline.editAPI.editCount == 1)

        await offline.model.saveEdit()
        #expect(offline.editAPI.editCount == 2)
    }
}
