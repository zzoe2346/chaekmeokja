import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 서버 422 `message`를 화면에 쓰던 곳마다, 서버 문구 대신 앱 문구가 보이는지(SEO-174).
///
/// 각 경우는 둘: 422 `VALIDATION_FAILED` → "입력한 내용을 확인해 주세요",
/// 대조군 422 `FAKE_UNKNOWN_CODE`(표에 없는 코드) → "잠시 뒤에 다시 해 주세요". 두 경우 모두 서버 message는 "테스트용 서버 문구".
@Suite
@MainActor
struct ServerMessageHiddenTests {
    private static let serverText = "테스트용 서버 문구"
    private static let appValidationText = "입력한 내용을 확인해 주세요"
    private static let retryLater = "잠시 뒤에 다시 해 주세요"

    /// (서버 에러, 화면에 보일 문구)
    private static let cases: [(error: APIError, expected: String)] = [
        (APIError.server(status: 422, code: "VALIDATION_FAILED", message: serverText), appValidationText),
        (APIError.server(status: 422, code: "FAKE_UNKNOWN_CODE", message: serverText), retryLater),
    ]

    @Test(
        "SEO-174 V5 설정 바꾸기 PATCH 422 VALIDATION_FAILED, 서버 message 테스트용 서버 문구 → 띠 입력한 내용을 확인해 주세요 / 대조군: 표에 없는 코드 → 잠시 뒤에 다시 해 주세요"
    )
    func settingsBanner() async throws {
        for (error, expected) in Self.cases {
            let harness = await SettingsChangeHarness.loaded(
                SettingsScreenFixtures.me(reviewEnabled: true, hidePreview: false),
                settingsAPI: FakeSettingsAPI(.failure(error))
            )

            await harness.model.setHidePreview(true)

            #expect(harness.settingsAPI.callCount == 1)
            #expect(harness.model.banner == expected)
            #expect(harness.model.banner != Self.serverText)
        }
    }

    @Test(
        "SEO-174 V6 해보기 상세 문구 고치기 PATCH 422 VALIDATION_FAILED, 서버 문구 → editError 입력한 내용을 확인해 주세요, 입력 그대로 / 대조군: 표에 없는 코드 → 잠시 뒤에 다시 해 주세요"
    )
    func actionDetailEditError() async throws {
        for (error, expected) in Self.cases {
            let api = FakeActionsAPI(
                todo: [],
                updates: [.failure(error)],
                details: [.success(ActionListFixtures.todo("act_1", content: "오늘 2분만 읽기"))]
            )
            let harness = ActionDetailHarness(actionsAPI: api)
            await harness.model.onAppear()
            harness.model.startEditing()
            harness.model.editText = "새 문구"

            await harness.model.saveEdit()

            #expect(api.updateCalls.count == 1)
            #expect(harness.model.editError == expected)
            #expect(harness.model.editError != Self.serverText)
            #expect(harness.model.isEditing == true)
            #expect(harness.model.editText == "새 문구")
        }
    }

    @Test(
        "SEO-174 V7 책 상세 고치기 PATCH 422 VALIDATION_FAILED, 서버 문구 → editError 입력한 내용을 확인해 주세요, 시트 그대로 / 대조군: 표에 없는 코드 → 잠시 뒤에 다시 해 주세요"
    )
    func bookDetailEditError() async throws {
        for (error, expected) in Self.cases {
            let api = FakeBookEditAPI(updates: [.failure(error)])
            let harness = BookEditHarness(
                book: BookDetailFixtures.book(title: "아주 작은 습관의 힘", author: nil),
                bookEditAPI: api
            )
            await harness.model.onAppear()
            harness.model.startEditing()
            harness.model.editTitle = "아주 긴 제목"

            await harness.model.saveEdit()

            #expect(api.updateCalls.count == 1)
            #expect(harness.model.editError == expected)
            #expect(harness.model.editError != Self.serverText)
            #expect(harness.model.editTitleError != Self.serverText)
            #expect(harness.model.isEditSheetPresented)
        }
    }

    @Test(
        "SEO-174 V8 책 추가 POST 422 VALIDATION_FAILED, 서버 문구 → 시트 message 입력한 내용을 확인해 주세요, 시트 그대로 / 대조군: 표에 없는 코드 → 잠시 뒤에 다시 해 주세요"
    )
    func bookAddMessage() async throws {
        for (error, expected) in Self.cases {
            let api = FakeBookAddAPI(.failure(error))
            let sheet = BookAddModel(
                bookAddAPI: api,
                titleMaxLength: BookAddFixtures.config.bookTitleMaxLength,
                authorMaxLength: BookAddFixtures.config.bookAuthorMaxLength
            )
            sheet.title = "데미안"

            await sheet.add()

            #expect(api.callCount == 1)
            #expect(sheet.message == expected)
            #expect(sheet.message != Self.serverText)
            #expect(!sheet.didFinish)
        }
    }

    @Test(
        "SEO-174 V9 계정 삭제 DELETE 422 VALIDATION_FAILED, 서버 문구 → 띠 입력한 내용을 확인해 주세요, 고른 사유 그대로 / 대조군: 표에 없는 코드 → 잠시 뒤에 다시 해 주세요"
    )
    func accountDeleteBanner() async throws {
        for (error, expected) in Self.cases {
            let api = FakeAccountDeleteAPI(results: [.failure(error)])
            let deleted = AccountDeleteCounter()
            let model = AccountDeleteModel(accountDeleteAPI: api, onDeleted: { deleted.record() })
            model.select(.hardToUse)
            await model.requestDelete()

            await model.confirmDelete()

            #expect(api.reasons.count == 1)
            #expect(model.banner == expected)
            #expect(model.banner != Self.serverText)
            #expect(model.reason == .hardToUse)
            #expect(deleted.count == 0)
        }
    }

    @Test(
        "SEO-174 V10 문장 고치기 PATCH 422 VALIDATION_FAILED, 서버 문구 → editError 입력한 내용을 확인해 주세요, 시트 그대로 / 대조군: 표에 없는 코드 → 잠시 뒤에 다시 해 주세요"
    )
    func highlightEditError() async throws {
        for (error, expected) in Self.cases {
            let harness = EditHarness(editAPI: EditFakeHighlightAPI(.failure(error)))
            await harness.model.onAppear()
            harness.model.startEdit()
            harness.model.editText = "새 글"

            await harness.model.saveEdit()

            #expect(harness.editAPI.editCount == 1)
            #expect(harness.model.editError == expected)
            #expect(harness.model.editError != Self.serverText)
            #expect(harness.model.isEditSheetPresented)
        }
    }

    @Test(
        "SEO-174 V11 문장 쪽수 저장 PATCH 422 VALIDATION_FAILED, 서버 문구 → 알림 pageError 입력한 내용을 확인해 주세요 / 대조군: 표에 없는 코드 → 잠시 뒤에 다시 해 주세요"
    )
    func highlightPageError() async throws {
        for (error, expected) in Self.cases {
            let harness = PageDeleteHarness(
                detail: HighlightDetailFixtures.detail(id: "hl_1", page: 132, photoId: "ph_1"),
                photosAPI: PageDeleteFakePhotosAPI(results: [.failure(error)])
            )
            await harness.model.onAppear()
            harness.model.startPageEdit()
            harness.model.pageText = "200"

            await harness.model.savePage()

            #expect(harness.photosAPI.callCount == 1)
            #expect(harness.model.isPageErrorPresented)
            #expect(harness.model.pageError == expected)
            #expect(harness.model.pageError != Self.serverText)
        }
    }

    @Test(
        "SEO-174 V12 내 문장 검색 GET 422 VALIDATION_FAILED, 서버 문구 → 검색 칸 아래 searchError 입력한 내용을 확인해 주세요 / 대조군: 표에 없는 코드 → 잠시 뒤에 다시 해 주세요"
    )
    func mySentencesSearchError() async throws {
        for (error, expected) in Self.cases {
            let api = KeyedHighlightListAPI(
                fallback: .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))))
            api.respond(query: "아주긴검색어", with: .failure(error))
            let harness = MySentencesFilterHarness(highlightsAPI: api)
            await harness.model.onAppear()

            await harness.model.searchTextChanged("아주긴검색어")

            #expect(api.calls.last == HighlightListCall(bookId: nil, query: "아주긴검색어", cursor: nil))
            #expect(harness.model.searchError == expected)
            #expect(harness.model.searchError != Self.serverText)
        }
    }
}
