import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
struct ErrorTextTests {
    private struct OtherError: Error {}

    @Test(
        "SEO-155 V2 ErrorText 고정 문구 → offline \"인터넷에 연결되어 있지 않아요\", offlineShowingCache는 마지막으로 불러온 내용, retryLater \"잠시 뒤에 다시 해 주세요\""
    )
    func fixedCopy() {
        #expect(ErrorText.offline == "인터넷에 연결되어 있지 않아요")
        #expect(ErrorText.offlineShowingCache == "인터넷에 연결되어 있지 않아요. 마지막으로 불러온 내용을 보여 드려요")
        #expect(ErrorText.retryLater == "잠시 뒤에 다시 해 주세요")
    }

    @Test(
        "SEO-155 V3 failed(save·edit·add·confirm) → 저장하지·고치지·추가하지·확인하지 못했어요. 다시 해 주세요"
    )
    func failedActionCopy() {
        #expect(ErrorText.failed(.save) == "저장하지 못했어요. 다시 해 주세요")
        #expect(ErrorText.failed(.edit) == "고치지 못했어요. 다시 해 주세요")
        #expect(ErrorText.failed(.add) == "추가하지 못했어요. 다시 해 주세요")
        #expect(ErrorText.failed(.confirm) == "확인하지 못했어요. 다시 해 주세요")
    }

    @Test(
        "SEO-155 V4 APIError.network → 동작이 있든 없든 \"인터넷에 연결되어 있지 않아요\" / 대조군: 같은 동작의 server 500은 \"고치지 못했어요. 다시 해 주세요\""
    )
    func networkIsOffline() {
        let offline = "인터넷에 연결되어 있지 않아요"
        #expect(ErrorText.message(for: APIError.network(.notConnectedToInternet)) == offline)
        #expect(ErrorText.message(for: APIError.network(.timedOut), failed: .edit) == offline)
        #expect(ErrorText.message(for: APIError.network(.notConnectedToInternet), failed: .save) == offline)

        let server = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "fake-message")
        #expect(ErrorText.message(for: server, failed: .edit) == "고치지 못했어요. 다시 해 주세요")
    }

    @Test(
        "SEO-155 V5 동작 없이 server 500·unexpected·다른 에러 → \"잠시 뒤에 다시 해 주세요\", 동작이 있으면 그 동작의 못했어요 문구"
    )
    func nonNetworkFailures() {
        let server = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "fake-message")
        let unexpected = APIError.unexpected(status: 502)
        let other = OtherError()

        #expect(ErrorText.message(for: server) == "잠시 뒤에 다시 해 주세요")
        #expect(ErrorText.message(for: unexpected) == "잠시 뒤에 다시 해 주세요")
        #expect(ErrorText.message(for: other) == "잠시 뒤에 다시 해 주세요")

        #expect(ErrorText.message(for: server, failed: .save) == "저장하지 못했어요. 다시 해 주세요")
        #expect(ErrorText.message(for: unexpected, failed: .add) == "추가하지 못했어요. 다시 해 주세요")
        #expect(ErrorText.message(for: other, failed: .confirm) == "확인하지 못했어요. 다시 해 주세요")
    }
}
